//
//  DiscoverViewModel.swift
//  DairoMUSIC-IOS
//
//  Created by zhoulq on 2026/11/07.
//

import SwiftUI
import Combine
import DairoUI_IOS

class DiscoverViewModel: ObservableObject {

    /// 轮播
    @Published var swiperList = [SwiperModel]()

    /// 推荐歌单分组
    @Published var usefulList = [UsefulModel]()

    /// 当前显示的轮播序号
    @Published var swiperIndex = 0

    init() {

        //先显示本地缓存,再从服务器更新
        DiscoverStore.shared.$swiperList.map{ $0 ?? [] }.assign(to: &self.$swiperList)
        DiscoverStore.shared.$usefulList.map{ $0 ?? [] }.assign(to: &self.$usefulList)
        self.loadData()

        //进入首页时在后台刷新我的歌单,其他页面用到时已经是最新的
        FavoriteStore.loadInBackground()
        MusicStore.loadInBackground()
    }

    /// 从服务器加载数据
    func loadData(){

        //登录、切换账号之后进入首页时刷新服务器配置
        ServerConfig.shared.load()
        DiscoverStore.shared.load()
    }

    /// 自动滚动到下一张轮播
    func nextSwiper(){
        guard self.swiperList.count > 1 else{
            return
        }
        withAnimation {
            self.swiperIndex = (self.swiperIndex + 1) % self.swiperList.count
        }
    }

    /// 轮播点击事件,推荐歌单在页面里跳转,这里处理其他类型
    func onSwiperClick(_ item: SwiperModel){
        guard let data = item.data, !data.isEmpty else{
            return
        }
        switch item.type{
        case 2://推荐单曲
            guard let id = Int64(data) else{
                return
            }
            MusicApi.detail(id: id).send{
                PlayerManager.shared.prepareAndPlay([$0], favoriteId: FavoriteId.NONE)
            }
        case 3://拨打电话
            if let url = URL(string: "tel://" + data){
                UIApplication.shared.open(url)
            }
        case 4://跳转网页
            if let url = URL(string: data){
                UIApplication.shared.open(url)
            }
        default:
            break
        }
    }
}
