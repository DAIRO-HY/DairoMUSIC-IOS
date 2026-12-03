//
//  LocalSyncUtil.swift
//  DairoMUSIC-IOS
//
//  Created by zhoulq on 2026/12/03.
//

import SwiftUI
import DairoUI_IOS

/// 本地歌曲添加到歌单时的同步方式
enum LocalSyncMode: Int, CaseIterable {

    /// 每次询问
    case ask = 0

    /// 只保存在本机
    case localOnly = 1

    /// 同步到服务器,仅自己可见
    case uploadPrivate = 2

    /// 同步到服务器并公开
    case uploadPublic = 3

    var label: String {
        switch self{
        case .ask:
            return "每次询问"
        case .localOnly:
            return "只保存在本机"
        case .uploadPrivate:
            return "同步,仅自己可见"
        case .uploadPublic:
            return "同步并公开"
        }
    }
}

/// 本地歌曲添加到歌单、同步到服务器,只在主线程调用
@MainActor
enum LocalSyncUtil {

    /// 正在上传的账号缓存名,同一个账号的歌曲依次上传
    private static var runningNames = Set<String>()

    /// 上传的歌曲在服务器上已经不存在
    private static let CODE_MUSIC_GONE = -1

    /// 上传使用的账号
    private struct UploadAccount {

        /// 账号的缓存名
        let name: String

        let domain: String

        let token: String

        /// 是否还是当前账号
        var isCurrent: Bool {
            return SettingStore.accountObjectName(LocalMusicStore.KEY_FAVORITE) == self.name
        }
    }

    /// 服务器返回的错误信息
    private struct ApiFailBody: Codable {
        let msg: String?
    }

    /// 网络请求失败
    private struct UploadError: Error {

        /// HTTP状态码,不是服务器返回的错误为0
        var code = 0

        let msg: String
    }

    /// 添加本地歌曲到歌单,按设置询问是否同步,一次添加多首时只询问一次
    static func add(_ musics: [MusicModel], favoriteId: Int64, success: @escaping () -> Void = {}) {
        let list = musics.filter{ LocalMusicStore.favorite(localId: $0.id, favoriteId: favoriteId) == nil }
        if list.isEmpty{
            Toast.show("歌单里已经有这首歌了")
            return
        }
        let mode = LocalSyncMode(rawValue: UserDefaults.standard.integer(forKey: SettingStore.KEY_LOCAL_SYNC_MODE)) ?? .ask
        if mode != .ask{
            LocalSyncUtil.save(list, favoriteId: favoriteId, mode: mode)
            success()
            return
        }
        LocalSyncUtil.ask(list, canLocalOnly: true){ mode in
            LocalSyncUtil.save(list, favoriteId: favoriteId, mode: mode)
            success()
        }
    }

    /// 同步已经在歌单里的本地歌曲
    static func sync(_ music: MusicModel, favoriteId: Int64) {
        LocalSyncUtil.ask([music], canLocalOnly: false){ mode in
            LocalSyncUtil.save([music], favoriteId: favoriteId, mode: mode)
        }
    }

    /// 弹出询问的页面
    private static func ask(_ musics: [MusicModel], canLocalOnly: Bool, onSelect: @escaping (_ mode: LocalSyncMode) -> Void) {

        //选择歌单的选项框关闭之后再弹出
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4){
            guard let top = ShareUtil.topController else{
                return
            }
            let vc = UIHostingController(rootView: AnyView(EmptyView()))
            vc.rootView = AnyView(LocalSyncPage(musics: musics, canLocalOnly: canLocalOnly){ [weak vc] mode in
                vc?.dismiss(animated: true){
                    if let mode{
                        onSelect(mode)
                    }
                }
            })
            vc.sheetPresentationController?.detents = [.medium(), .large()]
            top.present(vc, animated: true)
        }
    }

    /// 保存到歌单,需要同步的开始上传
    private static func save(_ musics: [MusicModel], favoriteId: Int64, mode: LocalSyncMode) {
        var list = LocalMusicStore.favorites
        for music in musics{

            //已经在歌单里的只修改同步方式,等待询问的过程中可能已经在上传了
            if let index = list.firstIndex(where: { $0.localId == music.id && $0.favoriteId == favoriteId && $0.state != .deleting }){
                if list[index].state != .uploading && mode != .localOnly{
                    list[index].state = .uploading
                    list[index].isPublic = mode == .uploadPublic
                }
                continue
            }
            list.append(LocalFavoriteModel(localId: music.id, favoriteId: favoriteId, state: mode == .localOnly ? .local : .uploading, isPublic: mode == .uploadPublic))
        }
        LocalMusicStore.favorites = list
        LocalSyncUtil.start()
    }

    /// 上传当前账号等待上传的歌曲,删除已经移除的;App启动、网络恢复、切换账号时也调用
    static func start() {
        guard SettingStore.isLogin, let name = SettingStore.accountObjectName(LocalMusicStore.KEY_FAVORITE), !LocalSyncUtil.runningNames.contains(name) else{
            return
        }
        if !LocalMusicStore.favorites(name: name).contains(where: { $0.state == .uploading || $0.state == .deleting }){
            return
        }
        LocalSyncUtil.runningNames.insert(name)

        //上传过程中可能切换账号,一直使用开始时的服务器和票据
        let account = UploadAccount(name: name, domain: SettingStore.domainNotNull, token: SettingStore.token)
        Task{ @MainActor in
            let background = UIApplication.shared.beginBackgroundTask(withName: "上传歌曲")

            //删除失败的这一次不再重试,下次开始时再删除
            var deleteFailKeys = Set<String>()
            while let item = LocalMusicStore.favorites(name: name).first(where: { $0.state == .uploading || ($0.state == .deleting && !deleteFailKeys.contains($0.key)) }){
                if item.state == .uploading{
                    await LocalSyncUtil.upload(item, account)
                } else if !(await LocalSyncUtil.delete(item, account)){
                    deleteFailKeys.insert(item.key)
                }
            }
            LocalSyncUtil.runningNames.remove(name)
            UIApplication.shared.endBackgroundTask(background)
        }
    }

    /// 上传一首歌并添加到歌单
    private static func upload(_ item: LocalFavoriteModel, _ account: UploadAccount) async {
        defer{
            LocalMusicStore.setProgress(item.localId, nil)
        }
        do{
            do{
                try await LocalSyncUtil.uploadAndAdd(item, account)
            } catch let error as UploadError where error.code == LocalSyncUtil.CODE_MUSIC_GONE{

                //以前上传的歌曲已经被服务器合并或者删除,重新上传一次
                LocalSyncUtil.update(item.key, account){
                    $0.musicId = nil
                    $0.musicPublic = nil
                }
                if let item = LocalSyncUtil.find(item.key, account), item.state == .uploading{
                    try await LocalSyncUtil.uploadAndAdd(item, account)
                }
            }
        } catch {

            //上传过程中已经移除的不改状态,接着会删除
            LocalSyncUtil.update(item.key, account){
                if $0.state == .uploading{
                    $0.state = .failed
                }
            }
            Toast.show((error as? UploadError)?.msg ?? "歌曲上传失败,请检查网络")
        }
    }

    /// 上传(已经上传过的不再上传)、修改公开状态、添加到歌单;过程中移除的不再继续,由删除处理
    private static func uploadAndAdd(_ item: LocalFavoriteModel, _ account: UploadAccount) async throws {
        if item.musicId == nil{
            guard let music = LocalMusicStore.list.first(where: { $0.id == item.localId }), let file = LocalMusicStore.fileUrl(music) else{
                throw UploadError(msg: "本地文件不存在")
            }
            LocalMusicStore.setProgress(item.localId, 0)

            //必须明确传isPublic,不传时服务器按公开处理
            var query = ["name": "\(-item.localId)." + file.pathExtension, "isPublic": item.isPublic ? "true" : "false", "title": String(music.nameText.prefix(300))]
            query["artist"] = music.artist.map{ String($0.prefix(128)) }
            query["album"] = music.album.map{ String($0.prefix(128)) }
            let musicId = try await LocalSyncUtil.uploadFile(file, query: query, account){ progress in
                LocalMusicStore.setProgress(item.localId, progress)
            }
            LocalSyncUtil.update(item.key, account){
                $0.musicId = musicId
                $0.musicPublic = item.isPublic
            }
        }
        guard let item = LocalSyncUtil.find(item.key, account), item.state == .uploading, let musicId = item.musicId else{
            return
        }

        //重试时改了公开状态的,先修改再添加到歌单
        if item.musicPublic != item.isPublic{
            do{
                try await LocalSyncUtil.request(ApiConst.MUSIC_UPLOAD_VISIBILITY, ["id": "\(musicId)", "isPublic": item.isPublic ? "true" : "false"], account)
            } catch let error as UploadError where error.code == 403 || error.code == 404{
                throw UploadError(code: LocalSyncUtil.CODE_MUSIC_GONE, msg: error.msg)
            }
            LocalSyncUtil.update(item.key, account){ $0.musicPublic = item.isPublic }
        }
        guard LocalSyncUtil.find(item.key, account)?.state == .uploading else{
            return
        }
        do{
            try await LocalSyncUtil.request(ApiConst.FAVORITE_ADD_MUSIC, ["favoriteId": "\(item.favoriteId)", "musicId": "\(musicId)"], account)
        } catch let error as UploadError where error.msg.contains("歌曲不存在"){
            throw UploadError(code: LocalSyncUtil.CODE_MUSIC_GONE, msg: error.msg)
        } catch let error as UploadError where error.msg.contains("已经有这首歌"){
            //上次已经添加成功,只是没有收到结果
        }

        //添加过程中移除的保留记录,接着会删除
        guard LocalSyncUtil.find(item.key, account)?.state == .uploading else{
            return
        }
        LocalSyncUtil.remove(item.key, account)
        LocalSyncUtil.reload(account)
    }

    /// 删除已经移除的歌曲在服务器上的文件,失败时返回false
    private static func delete(_ item: LocalFavoriteModel, _ account: UploadAccount) async -> Bool {
        guard let musicId = item.musicId else{//没有上传成功,服务器上没有
            LocalSyncUtil.remove(item.key, account)
            return true
        }
        do{

            //先从歌单移除
            try await LocalSyncUtil.ignoreNotFound{
                try await LocalSyncUtil.request(ApiConst.FAVORITE_REMOVE_MUSIC, ["favoriteId": "\(item.favoriteId)", "musicId": "\(musicId)"], account, method: "DELETE")
            }

            //合并之后其他歌单也可能在用同一首歌,这时只移除,不删除
            if !account.isCurrent || !MusicStore.userMusic.contains(where: { $0.id == musicId && $0.favoriteId != item.favoriteId }){
                try await LocalSyncUtil.ignoreNotFound{
                    try await LocalSyncUtil.request(ApiConst.MUSIC_UPLOAD_DELETE, ["id": "\(musicId)"], account)
                }
            }
        } catch {
            return false
        }
        LocalSyncUtil.remove(item.key, account)
        LocalSyncUtil.reload(account)
        return true
    }

    /// 已经不存在、不是自己的(合并到了曲库)当作成功
    private static func ignoreNotFound(_ block: () async throws -> Void) async throws {
        do{
            try await block()
        } catch let error as UploadError where error.code == 403 || error.code == 404{
            return
        }
    }

    /// 还是当前账号时刷新歌单
    private static func reload(_ account: UploadAccount) {
        if account.isCurrent{
            FavoriteStore.loadInBackground()
            MusicStore.loadInBackground()
        }
    }

    /// 查找一条记录
    private static func find(_ key: String, _ account: UploadAccount) -> LocalFavoriteModel? {
        return LocalMusicStore.favorites(name: account.name).first{ $0.key == key }
    }

    /// 修改一条记录
    private static func update(_ key: String, _ account: UploadAccount, _ change: (inout LocalFavoriteModel) -> Void) {
        var list = LocalMusicStore.favorites(name: account.name)
        guard let index = list.firstIndex(where: { $0.key == key }) else{
            return
        }
        change(&list[index])
        LocalMusicStore.saveFavorites(list, name: account.name)
    }

    /// 去掉一条记录
    private static func remove(_ key: String, _ account: UploadAccount) {
        LocalMusicStore.saveFavorites(LocalMusicStore.favorites(name: account.name).filter{ $0.key != key }, name: account.name)
    }

    /// 上传文件,返回歌曲ID
    private static func uploadFile(_ file: URL, query: [String: String], _ account: UploadAccount, onProgress: @escaping @MainActor (Int) -> Void) async throws -> Int64 {
        guard let url = URL(string: account.domain + ApiConst.MUSIC_UPLOAD + "?" + LocalSyncUtil.encode(query)) else{
            throw UploadError(msg: "服务器地址不正确")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.setValue("Bearer " + account.token, forHTTPHeaderField: "Authorization")
        request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        let (data, response) = try await URLSession.shared.upload(for: request, fromFile: file, delegate: UploadProgressDelegate(onProgress))
        try LocalSyncUtil.check(data, response)
        guard let id = String(data: data, encoding: .utf8).flatMap({ Int64($0.trimmingCharacters(in: .whitespacesAndNewlines)) }) else{
            throw UploadError(msg: "服务器返回数据格式不正确")
        }
        return id
    }

    /// 提交表单
    private static func request(_ path: String, _ parameter: [String: String], _ account: UploadAccount, method: String = "POST") async throws {
        guard let url = URL(string: account.domain + path) else{
            throw UploadError(msg: "服务器地址不正确")
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 15
        request.setValue("Bearer " + account.token, forHTTPHeaderField: "Authorization")
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(LocalSyncUtil.encode(parameter).utf8)
        let (data, response) = try await URLSession.shared.data(for: request)
        try LocalSyncUtil.check(data, response)
    }

    /// 检查返回的状态码
    private static func check(_ data: Data, _ response: URLResponse) throws {
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        switch code{
        case 200:
            return
        case 401:
            throw UploadError(code: code, msg: "登录已失效,歌曲上传失败")
        case 403:
            throw UploadError(code: code, msg: "当前账号没有上传权限")
        case 404:
            throw UploadError(code: code, msg: "歌单或者歌曲不存在")
        default:
            let msg = (try? JSONDecoder().decode(ApiFailBody.self, from: data))?.msg ?? String(data: data, encoding: .utf8) ?? ""
            throw UploadError(code: code, msg: msg.isEmpty || msg.count > 100 ? "歌曲上传失败" : msg)
        }
    }

    private static func encode(_ parameter: [String: String]) -> String {
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return parameter.map{ $0.key + "=" + ($0.value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "") }.joined(separator: "&")
    }
}

/// 上传进度,每10%通知一次
private final class UploadProgressDelegate: NSObject, URLSessionTaskDelegate {

    private let onProgress: @MainActor (Int) -> Void

    init(_ onProgress: @escaping @MainActor (Int) -> Void) {
        self.onProgress = onProgress
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64, totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        guard totalBytesExpectedToSend > 0 else{
            return
        }
        let progress = Int(totalBytesSent * 10 / totalBytesExpectedToSend) * 10
        Task{ @MainActor in
            self.onProgress(progress)
        }
    }
}
