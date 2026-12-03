//
//  DiscoverStore.swift
//  DairoMUSIC-IOS
//
//  Created by zhoulq on 2026/12/03.
//

import Foundation
import DairoUI_IOS

/// 发现页的内容,没有轮播和推荐歌单时隐藏发现页
final class DiscoverStore: ObservableObject {

    static let shared = DiscoverStore()

    /// 轮播的本地缓存名
    private static let KEY_SWIPER = "discover_swiper"

    /// 推荐歌单的本地缓存名
    private static let KEY_USEFUL = "discover_useful"

    /// 轮播,还没有从服务器获取过时为nil
    @Published private(set) var swiperList: [SwiperModel]?

    /// 推荐歌单分组,还没有从服务器获取过时为nil
    @Published private(set) var usefulList: [UsefulModel]?

    private init() {
        self.restore()
    }

    /// 是否显示发现页,还没有获取到内容时先显示
    var isVisible: Bool {
        guard let swiperList = self.swiperList, let usefulList = self.usefulList else{
            return true
        }
        return !swiperList.isEmpty || usefulList.contains{ !$0.favorites.isEmpty }
    }

    /// 读取当前账号的本地缓存,切换账号之后也调用
    func restore() {
        self.swiperList = SettingStore.accountObjectName(DiscoverStore.KEY_SWIPER).flatMap{ LocalObjectUtil.read([SwiperModel].self, $0) }
        self.usefulList = SettingStore.accountObjectName(DiscoverStore.KEY_USEFUL).flatMap{ LocalObjectUtil.read([UsefulModel].self, $0) }
    }

    /// 从服务器加载,过程中切换了账号时丢弃结果
    func load() {
        guard let swiperName = SettingStore.accountObjectName(DiscoverStore.KEY_SWIPER), let usefulName = SettingStore.accountObjectName(DiscoverStore.KEY_USEFUL) else{
            return
        }
        HomeApi.swiper().hide().send{ list in
            _ = LocalObjectUtil.write(list, swiperName)
            if SettingStore.accountObjectName(DiscoverStore.KEY_SWIPER) == swiperName{
                self.swiperList = list
            }
        }
        HomeApi.useful().hide().send{ list in
            _ = LocalObjectUtil.write(list, usefulName)
            if SettingStore.accountObjectName(DiscoverStore.KEY_USEFUL) == usefulName{
                self.usefulList = list
            }
        }
    }
}
