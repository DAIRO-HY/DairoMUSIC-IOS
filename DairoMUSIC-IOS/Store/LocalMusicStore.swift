//
//  LocalMusicStore.swift
//  DairoMUSIC-IOS
//
//  Created by zhoulq on 2026/12/03.
//

import AVFoundation
import DairoUI_IOS

/// 添加到歌单的本地歌曲,同步到服务器之后删除这条记录,改为显示服务器上的歌曲
struct LocalFavoriteModel: Codable, Hashable {

    /// 同步状态
    enum State: Int, Codable {

        /// 只保存在本机
        case local

        /// 等待上传、上传中
        case uploading

        /// 上传失败
        case failed

        /// 已经从歌单移除,等待删除服务器上的歌曲,列表里不显示
        case deleting
    }

    /// 记录的唯一标识,移除之后重新添加到同一个歌单算新的记录,不会和上传中的旧记录混在一起
    var key = UUID().uuidString

    /// 本地歌曲ID
    var localId: Int64

    /// 所在的歌单ID
    var favoriteId: Int64

    /// 同步状态
    var state: State

    /// 上传之后是否公开
    var isPublic: Bool

    /// 已经上传得到的歌曲ID,添加到歌单失败时重试不用再上传
    var musicId: Int64?

    /// 上传的歌曲在服务器上是否公开,和isPublic不一样时需要修改
    var musicPublic: Bool?
}

extension LocalFavoriteModel {

    /// 以前保存的记录没有唯一标识,用歌曲ID和歌单ID代替,每次读取都一样
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.localId = try values.decode(Int64.self, forKey: .localId)
        self.favoriteId = try values.decode(Int64.self, forKey: .favoriteId)
        self.state = try values.decode(State.self, forKey: .state)
        self.isPublic = try values.decode(Bool.self, forKey: .isPublic)
        self.musicId = try values.decodeIfPresent(Int64.self, forKey: .musicId)

        //以前重试时会按isPublic重新上传,已经上传的公开状态就是isPublic
        self.musicPublic = try values.decodeIfPresent(Bool.self, forKey: .musicPublic) ?? (self.musicId == nil ? nil : self.isPublic)
        self.key = try values.decodeIfPresent(String.self, forKey: .key) ?? "\(self.localId)_\(self.favoriteId)"
    }
}

/**
 本地音乐:从"文件"导入的歌曲复制到App里保存,所有账号共用
 本地歌曲的ID是负数,和服务器的歌曲(正数)、采集平台的歌曲(0)区分
 添加到歌单的记录按账号保存
 只在主线程修改
 */
enum LocalMusicStore {

    /// 本地歌曲列表的文件名
    private static let KEY_LIST = "local_music"

    /// 添加到歌单的本地歌曲的文件名
    static let KEY_FAVORITE = "local_favorite"

    /// 封面地址的前缀,后面是文件名
    private static let LOGO_PREFIX = "local-music://"

    /// 可以导入的格式,都是系统播放器能播放、服务器能接收的
    static let ALLOW_EXTS: Set<String> = ["mp3", "m4a", "aac", "wav", "flac"]

    private static var mList: [MusicModel]?

    /// 上传进度(百分比),key是本地歌曲ID
    private static var mProgress = [Int64: Int]()

    /// 保存歌曲文件的目录
    private static var folder: URL {
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!.appendingPathComponent("local_music")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// 本地歌曲,最近导入的在前面
    static var list: [MusicModel] {
        get{
            if let list = LocalMusicStore.mList{
                return list
            }
            let list = LocalObjectUtil.read([MusicModel].self, LocalMusicStore.KEY_LIST) ?? []
            LocalMusicStore.mList = list
            return list
        }
        set{
            LocalMusicStore.mList = newValue
            _ = LocalObjectUtil.write(newValue, LocalMusicStore.KEY_LIST)
            LocalMusicStore.postChange()
        }
    }

    /// 歌曲文件
    static func fileUrl(_ music: MusicModel) -> URL? {
        guard let name = music.localFile else{
            return nil
        }
        let url = LocalMusicStore.folder.appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    /// 本地封面的文件路径,不是本地封面时返回nil
    static func logoPath(_ logo: String) -> String? {
        guard logo.hasPrefix(LocalMusicStore.LOGO_PREFIX) else{
            return nil
        }
        return LocalMusicStore.folder.appendingPathComponent(String(logo.dropFirst(LocalMusicStore.LOGO_PREFIX.count))).path
    }

    /// 导入歌曲文件,复制到App里并读取歌名、歌手、专辑、封面
    /// - Returns: 没有导入成功的文件数
    @MainActor
    static func importFiles(_ urls: [URL]) async -> Int {
        var failCount = 0
        for url in urls{
            guard let music = await LocalMusicStore.importFile(url, id: LocalMusicStore.newId()) else{
                failCount += 1
                continue
            }
            LocalMusicStore.list.insert(music, at: 0)
        }
        return failCount
    }

    /// 新的本地歌曲ID,用时间生成,删除之后也不会重复使用
    private static func newId() -> Int64 {
        let id = -Int64(Date().timeIntervalSince1970 * 1000)
        return min(id, (LocalMusicStore.list.map{ $0.id }.min() ?? 0) - 1)
    }

    /// 导入一个文件,失败时返回nil
    private static func importFile(_ source: URL, id: Int64) async -> MusicModel? {
        let ext = source.pathExtension.lowercased()
        guard LocalMusicStore.ALLOW_EXTS.contains(ext) else{
            return nil
        }
        let name = "\(-id)"
        let target = LocalMusicStore.folder.appendingPathComponent(name + "." + ext)
        let isCopied = await Task.detached{
            let isAccess = source.startAccessingSecurityScopedResource()
            defer{
                if isAccess{
                    source.stopAccessingSecurityScopedResource()
                }
            }
            return (try? FileManager.default.copyItem(at: source, to: target)) != nil
        }.value
        guard isCopied else{
            return nil
        }
        let asset = AVURLAsset(url: target)

        //不能播放的(损坏的、有版权保护的)不导入
        guard let (isPlayable, isProtected, duration) = try? await asset.load(.isPlayable, .hasProtectedContent, .duration), isPlayable, !isProtected else{
            try? FileManager.default.removeItem(at: target)
            return nil
        }
        var music = MusicModel(id: id, name: source.deletingPathExtension().lastPathComponent)
        music.localFile = target.lastPathComponent
        music.duration = duration.isNumeric ? Int64(duration.seconds * 1000) : nil
        for item in (try? await asset.load(.commonMetadata)) ?? []{
            switch item.commonKey{
            case .commonKeyTitle?:
                music.name = await LocalMusicStore.text(item) ?? music.name
            case .commonKeyArtist?:
                music.artist = await LocalMusicStore.text(item)
            case .commonKeyAlbumName?:
                music.album = await LocalMusicStore.text(item)
            case .commonKeyArtwork?:
                let logoName = name + ".logo"
                if let data = try? await item.load(.dataValue), (try? data.write(to: LocalMusicStore.folder.appendingPathComponent(logoName))) != nil{
                    music.logo = LocalMusicStore.LOGO_PREFIX + logoName
                }
            default:
                break
            }
        }
        return music
    }

    /// 读取文字信息,空白的当作没有
    private static func text(_ item: AVMetadataItem) async -> String? {
        let value = (try? await item.load(.stringValue))?.trimmingCharacters(in: .whitespacesAndNewlines)
        return value?.isEmpty == false ? value : nil
    }

    /// 删除本地歌曲和文件,已经同步到服务器的不受影响
    static func delete(_ music: MusicModel) {
        LocalMusicStore.removeFavorites{ $0.localId == music.id }
        if let url = LocalMusicStore.fileUrl(music){
            try? FileManager.default.removeItem(at: url)
        }
        if let path = music.logo.flatMap({ LocalMusicStore.logoPath($0) }){
            try? FileManager.default.removeItem(atPath: path)
        }
        LocalMusicStore.list.removeAll{ $0.id == music.id }
    }

    /*----------------------------------------------------------------------------------*/

    /// 当前账号添加到歌单的本地歌曲
    static var favorites: [LocalFavoriteModel] {
        get{
            return SettingStore.accountObjectName(LocalMusicStore.KEY_FAVORITE).map{ LocalMusicStore.favorites(name: $0) } ?? []
        }
        set{
            if let name = SettingStore.accountObjectName(LocalMusicStore.KEY_FAVORITE){
                LocalMusicStore.saveFavorites(newValue, name: name)
            }
        }
    }

    /// 读取指定账号的记录,上传过程中可能切换了账号
    /// - Parameter name: 账号的缓存名
    static func favorites(name: String) -> [LocalFavoriteModel] {
        return LocalObjectUtil.read([LocalFavoriteModel].self, name) ?? []
    }

    /// 保存指定账号的记录
    static func saveFavorites(_ list: [LocalFavoriteModel], name: String) {
        _ = LocalObjectUtil.write(list, name)
        LocalMusicStore.postChange()
    }

    /// 歌单里的本地歌曲
    static func musics(favoriteId: Int64) -> [MusicModel] {
        let ids = LocalMusicStore.favorites.filter{ $0.favoriteId == favoriteId && $0.state != .deleting }.map{ $0.localId }
        if ids.isEmpty{
            return []
        }
        return ids.compactMap{ id in
            var music = LocalMusicStore.list.first{ $0.id == id }
            music?.favoriteId = favoriteId
            return music
        }
    }

    /// 从歌单移除,已经上传或者正在上传的保留记录,等服务器上的歌曲删除之后再去掉
    static func removeFavorites(where isRemove: (LocalFavoriteModel) -> Bool) {
        LocalMusicStore.favorites = LocalMusicStore.favorites.compactMap{ item in
            guard isRemove(item) else{
                return item
            }
            if item.musicId == nil && item.state != .uploading{
                return nil
            }
            var item = item
            item.state = .deleting
            return item
        }
        Task{ @MainActor in
            LocalSyncUtil.start()
        }
    }

    /// 歌单里的记录
    static func favorite(localId: Int64, favoriteId: Int64) -> LocalFavoriteModel? {
        return LocalMusicStore.favorites.first{ $0.localId == localId && $0.favoriteId == favoriteId && $0.state != .deleting }
    }

    /// 列表里显示的状态
    static func stateText(_ music: MusicModel) -> String {
        guard let favoriteId = music.favoriteId, let item = LocalMusicStore.favorite(localId: music.id, favoriteId: favoriteId) else{
            return "本机"
        }
        switch item.state{
        case .local:
            return "本机"
        case .uploading:
            return LocalMusicStore.mProgress[music.id].map{ "上传中\($0)%" } ?? "等待上传"
        case .failed, .deleting:
            return "上传失败"
        }
    }

    /// 更新上传进度,nil表示没有在上传
    static func setProgress(_ localId: Int64, _ value: Int?) {
        if LocalMusicStore.mProgress[localId] == value{
            return
        }
        LocalMusicStore.mProgress[localId] = value
        LocalMusicStore.postChange()
    }

    private static func postChange() {
        NotificationCenter.default.post(name: EventName.MUSIC_CHANGE, object: nil)
    }
}
