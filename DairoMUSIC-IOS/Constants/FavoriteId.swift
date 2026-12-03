//
//  FavoriteId.swift
//  DairoMUSIC-IOS
//
//  Created by zhoulq on 2026/11/07.
//

/// 播放列表的来源,大于0时为歌单ID
enum FavoriteId {

    /// 没有来源,例如首页推荐的单曲
    static let NONE: Int64 = 0

    /// 来自搜索页面
    static let SEARCH: Int64 = -1

    /// 来自最近播放
    static let RECENT: Int64 = -2

    /// 来自本地音乐
    static let LOCAL: Int64 = -3
}
