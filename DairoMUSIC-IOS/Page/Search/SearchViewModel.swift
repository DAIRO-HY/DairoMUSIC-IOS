//
//  SearchViewModel.swift
//  DairoMUSIC-IOS
//
//  Created by zhoulq on 2026/11/07.
//

import SwiftUI
import DairoUI_IOS

class SearchViewModel: ObservableObject {

    /// 搜索历史的本地缓存名
    private static let KEY_HISTORY = "search_history"

    /// 最多保存的搜索历史数
    private static let MAX_HISTORY_COUNT = 20

    /// 搜索关键词
    @Published var key = ""

    /// 搜索结果,服务器把曲库和采集平台(id为0)的结果合并返回
    @Published var musicList = [MusicModel]()

    /// 是否正在搜索,服务器要等采集平台搜完才返回,最多10秒左右
    @Published var isSearching = false

    /// 是否已经搜索过,没有搜索时显示搜索历史
    @Published var isSearched = false

    /// 搜索历史
    @Published var history = [String]()

    /// 上一次的请求,重新搜索时取消
    private var request: ApiHttpBase?

    init() {
        self.history = SettingStore.accountObjectName(SearchViewModel.KEY_HISTORY).flatMap{ LocalObjectUtil.read([String].self, $0) } ?? []
    }

    /// 搜索,不显示等待框,等待期间可以返回、修改关键词重新搜索
    func search(){
        let key = self.key.trim()
        if key.isEmpty{
            return
        }
        self.addHistory(key)

        //取消的请求不会回调,旧请求的结果不会覆盖新的
        self.request?.cancel()
        self.isSearched = true
        self.musicList = []
        self.isSearching = true
        self.request = MusicApi.search(key: key).hide().finish{
            self.isSearching = false
        }.send{
            self.musicList = $0
        }
    }

    /// 结果里是否有采集平台的歌曲
    var hasCollect: Bool {
        return self.musicList.contains{ $0.id == 0 }
    }

    /// 点击搜索历史
    func onHistoryClick(_ key: String){
        self.key = key
        self.search()
    }

    /// 关键词清空时回到搜索历史
    func onKeyChange(){
        if self.key.isEmpty{
            self.isSearched = false
        }
    }

    /// 播放搜索结果
    func play(_ list: [MusicModel], index: Int){
        PlayerManager.shared.prepareAndPlay(list, index: index, favoriteId: FavoriteId.SEARCH)
    }

    /// 添加到搜索历史
    private func addHistory(_ key: String){
        self.history.removeAll{ $0 == key }
        self.history.insert(key, at: 0)
        if self.history.count > SearchViewModel.MAX_HISTORY_COUNT{
            self.history.removeLast(self.history.count - SearchViewModel.MAX_HISTORY_COUNT)
        }
        self.saveHistory()
    }

    /// 清空搜索历史
    func onClearHistoryClick(){
        self.history = []
        self.saveHistory()
    }

    private func saveHistory(){
        if let name = SettingStore.accountObjectName(SearchViewModel.KEY_HISTORY){
            _ = LocalObjectUtil.write(self.history, name)
        }
    }
}
