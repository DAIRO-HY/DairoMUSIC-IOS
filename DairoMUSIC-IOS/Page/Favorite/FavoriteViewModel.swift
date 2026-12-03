//
//  FavoriteViewModel.swift
//  DairoMUSIC-IOS
//
//  Created by zhoulq on 2026/11/07.
//

import SwiftUI
import Combine
import DairoUI_IOS

class FavoriteViewModel: ObservableObject {

    /// "我喜欢"歌单
    @Published var likeFavorite: FavoriteModel?

    /// 自己创建的歌单
    @Published var userFavorites = [FavoriteModel]()

    /// 最近播放的歌曲数
    @Published var recentCount = 0

    /// 本地音乐的歌曲数
    @Published var localCount = 0

    /// 新建歌单的名字
    @Published var createName = ""

    private var cancellables = Set<AnyCancellable>()

    init() {
        NotificationCenter.default.publisher(for: EventName.FAVORITE_CHANGE).merge(with: NotificationCenter.default.publisher(for: EventName.MUSIC_CHANGE)).sink{ [weak self] _ in
            self?.loadData()
        }.store(in: &self.cancellables)
        NotificationCenter.default.publisher(for: EventName.RECENT_CHANGE).sink{ [weak self] _ in
            self?.recentCount = MusicStore.recentMusic.count
        }.store(in: &self.cancellables)
        self.loadData()
        self.recentCount = MusicStore.recentMusic.count

        //先显示本地缓存,再从服务器更新
        FavoriteStore.loadInBackground()
        MusicStore.loadInBackground()

        //发现页隐藏时不会打开,在这里刷新服务器配置和发现页的内容
        ServerConfig.shared.load()
        DiscoverStore.shared.load()
    }

    /// 加载本地的歌单
    private func loadData(){
        self.localCount = LocalMusicStore.list.count
        var list = FavoriteStore.list

        //加上只在本机的歌曲
        for i in list.indices{
            list[i].musicCount += LocalMusicStore.musics(favoriteId: list[i].id).count
        }
        self.likeFavorite = list.first{ $0.isLike }
        self.userFavorites = list.filter{ !$0.isLike }
    }

    /// 新建歌单
    func onCreateClick(){
        let name = self.createName.trim()
        if name.isEmpty{
            Toast.show("请输入歌单名")
            return
        }
        FavoriteApi.add(name: name).send{ _ in
            Toast.show("创建成功")
            FavoriteStore.loadInBackground()
        }
    }

    /// 删除歌单
    func onDeleteClick(_ favorite: FavoriteModel){
        FavoriteApi.delete(id: favorite.id).send{
            Toast.show("删除成功")
            LocalMusicStore.removeFavorites{ $0.favoriteId == favorite.id }
            FavoriteStore.loadInBackground()
            MusicStore.loadInBackground()
        }
    }

    /// 拖动排序之后保存,"我喜欢"始终排在最前面
    func onMove(from: IndexSet, to: Int){
        self.userFavorites.move(fromOffsets: from, toOffset: to)
        var ids = self.userFavorites.map{ $0.id }
        if let like = self.likeFavorite{
            ids.insert(like.id, at: 0)
        }
        FavoriteApi.sort(ids: ids).hide().send{
            FavoriteStore.loadInBackground()
        }
    }
}
