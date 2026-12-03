//
//  HomePage.swift
//  DairoMUSIC-IOS
//
//  Created by zhoulq on 2026/12/03.
//

import SwiftUI

/// 首页:发现页有内容时显示发现页,没有内容时显示音乐页
struct HomePage: View {

    /// 打开之后只会从发现页变成音乐页,避免正在看音乐页时突然切换
    @State private var isDiscover = DiscoverStore.shared.isVisible

    @ObservedObject private var store = DiscoverStore.shared

    var body: some View {
        ZStack{
            if self.isDiscover{
                DiscoverPage()
            } else {
                FavoritePage()
            }
        }
        .onChange(of: self.store.isVisible){ isVisible in
            if !isVisible{
                self.isDiscover = false
            }
        }
    }
}
