//
//  MusicInfoPage.swift
//  DairoMUSIC-IOS
//
//  Created by zhoulq on 2026/11/07.
//

import SwiftUI
import DairoUI_IOS

/// 歌曲信息和操作,从下方弹出
struct MusicInfoPage: View {

    @StateObject private var vm: MusicInfoViewModel

    /// 显示收藏到歌单的选择
    @State private var showFavoritePicker = false

    /// 显示从歌单删除的确认框
    @State private var showRemoveAlert = false

    /// 显示下载音质的选择
    @State private var showDownloadPicker = false

    /// 显示删除下载的确认(只下载了一种音质时)
    @State private var showDeleteDownloadAlert = false

    /// 显示删除哪种音质的选择(下载了多种音质时)
    @State private var showDeleteDownloadPicker = false

    /// 显示审核状态的选择
    @State private var showAuditPicker = false

    /// 显示拒绝的确认框
    @State private var showRejectAlert = false

    /// 显示是否公开的选择
    @State private var showVisibilityPicker = false

    /// 显示从服务器删除的确认框
    @State private var showDeleteUploadAlert = false

    /// 服务器配置和VIP状态:服务器不允许发送文件时不显示"发送歌曲文件",非VIP点击时提示
    @ObservedObject private var config = ServerConfig.shared

    @Environment(\.dismiss) private var dismiss

    /// - Parameter favoriteId: 歌曲所在的我的歌单,不在我的歌单里时为nil
    init(_ music: MusicModel, favoriteId: Int64?) {
        self._vm = StateObject(wrappedValue: MusicInfoViewModel(music, favoriteId: favoriteId))
    }

    var body: some View {
        let music = self.vm.music
        SettingStack(embedInNavigationStack: true) {
            SettingPage(title: "歌曲信息") {
                SettingCustomView{
                    HStack(spacing: 12){
                        MusicImage(music.logo)
                            .frame(width: 64, height: 64)
                            .cornerRadius(8)
                        VStack(alignment: .leading, spacing: 4){
                            Text(music.nameText).font(.headline).lineLimit(2)
                            Text(music.artistText).font(.subheadline).foregroundColor(.secondary).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal)
                }
                //没有登录时(只播放本地音乐)没有歌单
                if SettingStore.isLogin{
                    SettingGroup{
                        SettingButton(self.vm.isLike ? "取消喜欢" : "喜欢", action: self.vm.onLikeClick)
                            .icon(self.vm.isLike ? "heart.slash.fill" : "heart.fill", backgroundColor: .like)
                        SettingButton("收藏到歌单"){
                            self.showFavoritePicker = true
                        }
                        .icon("plus", backgroundColor: .theme)
                        if self.vm.favorite != nil{
                            SettingButton("从「\(self.vm.favorite!.name)」删除"){
                                self.showRemoveAlert = true
                            }
                            .icon("trash.fill", backgroundColor: .red)
                        }
                        if music.isLocal && self.vm.favorite != nil{
                            SettingButton("同步到服务器", tip: LocalMusicStore.stateText(music), action: self.vm.onSyncClick)
                                .icon("arrow.up.circle.fill", backgroundColor: .green)
                        }

                        //别人打不开不公开的歌曲,不能分享
                        if !music.isLocal && music.isPublic != false && music.isUnavailable != true{
                            SettingButton("分享", action: self.vm.onShareClick)
                                .icon("square.and.arrow.up", backgroundColor: .blue)
                        }
                        if !music.isLocal && music.isUnavailable != true{
                            SettingButton("离线缓存", tip: self.vm.downloadedText){
                                self.showDownloadPicker = true
                            }
                            .icon("arrow.down.circle.fill", backgroundColor: .green)
                        }

                        //下载完成之后可以通过隔空投送、其他App发送歌曲文件,服务器不允许发送时不显示,非VIP点击时提示需要VIP
                        if self.config.allowSendFile && self.vm.sendFile != nil{
                            SettingButton("发送歌曲文件", tip: self.config.isVipLimited ? "需要VIP" : "隔空投送等", action: self.vm.onSendFileClick)
                                .icon("paperplane.fill", backgroundColor: .orange)
                        }

                        //已经下载的可以删除,不允许下载时也可以删除
                        if !self.vm.downloads.isEmpty{
                            SettingButton("删除离线缓存"){
                                if self.vm.downloads.count == 1{
                                    self.showDeleteDownloadAlert = true
                                } else {
                                    self.showDeleteDownloadPicker = true
                                }
                            }
                            .icon("trash.circle.fill", backgroundColor: .red)
                        }
                    }
                }
                if music.isMine == true{
                    SettingGroup(footer: "改为仅自己可见之后,收藏了这首歌的其他人不能再播放"){
                        SettingButton("谁可以听", tip: music.isPublic == false ? "仅自己可见" : "公开"){
                            self.showVisibilityPicker = true
                        }
                        .icon("eye.fill", backgroundColor: .indigo)
                        SettingButton("从服务器删除"){
                            self.showDeleteUploadAlert = true
                        }
                        .icon("xmark.bin.fill", backgroundColor: .red)
                    }
                }
                SettingGroup{
                    SettingText(title: "歌手：" + music.artistText)
                    SettingText(title: "专辑：" + (music.album ?? "未知专辑"))

                    //本地歌曲没有音质信息
                    if !music.isLocal{
                        SettingText(title: "最高音质：" + MusicModel.qualityText(music.maxBitRate))
                        SettingText(title: "当前音质：" + MusicModel.qualityText(self.vm.displayFile?.bitRate) + (self.vm.displayTag.map{ "(" + $0 + ")" } ?? ""))
                        SettingText(title: "文件大小：" + (self.vm.displayFile.map{ $0.size.fileSize } ?? "未知"))
                    }
                    SettingText(title: "时长：" + (music.duration.map{ $0.timeFormat } ?? "未知"))
                }
                if music.id > 0{
                    SettingGroup{

                        //只有信任会员可以审核
                        if self.vm.isFriend{
                            SettingButton("审核状态", tip: self.vm.auditText){
                                self.showAuditPicker = true
                            }
                            .icon("checkmark.shield.fill", backgroundColor: .teal)
                        }
                        SettingNavigationLink("纠错", tip: "歌名、歌手、专辑不对"){
                            MusicCorrectPage(music).anyView
                        }
                        .icon("pencil", backgroundColor: .orange)
                        SettingNavigationLink("投诉", tip: "音质、内容有问题"){
                            MusicComplaintPage(musicId: music.id).anyView
                        }
                        .icon("exclamationmark.bubble.fill", backgroundColor: .gray)
                    }
                }
            }
        }
        .confirmationDialog("收藏到歌单", isPresented: self.$showFavoritePicker, titleVisibility: .visible){
            ForEach(self.vm.favoriteList, id: \.id){ favorite in
                Button(favorite.name){
                    self.vm.onAddToFavoriteClick(favorite)
                }
            }
            Button("取消", role: .cancel){}
        }
        .confirmationDialog("选择离线缓存的音质", isPresented: self.$showDownloadPicker, titleVisibility: .visible){
            ForEach(MusicDownloadUtil.qualities(music), id: \.self){ quality in
                Button(quality.label){
                    self.vm.onDownloadClick(quality)
                }
            }
            Button("取消", role: .cancel){}
        }
        .alert("确定删除离线缓存的歌曲吗？", isPresented: self.$showDeleteDownloadAlert){
            Button("删除", role: .destructive){
                self.vm.onDeleteDownloadClick(self.vm.downloads)
            }
            Button("取消", role: .cancel){}
        } message: {
            Text(self.vm.downloads.first.map{ self.vm.downloadLabel($0) } ?? "")
        }
        .confirmationDialog("删除离线缓存", isPresented: self.$showDeleteDownloadPicker, titleVisibility: .visible){
            ForEach(self.vm.downloads, id: \.id){ info in
                Button(self.vm.downloadLabel(info), role: .destructive){
                    self.vm.onDeleteDownloadClick([info])
                }
            }
            Button("全部删除", role: .destructive){
                self.vm.onDeleteDownloadClick(self.vm.downloads)
            }
            Button("取消", role: .cancel){}
        }
        .confirmationDialog("审核状态", isPresented: self.$showAuditPicker, titleVisibility: .visible){
            ForEach(MusicInfoViewModel.AUDIT_STATES, id: \.0){ state in
                Button(state.1){
                    if state.0 == 2{

                        //选项框关闭之后再弹出确认框
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3){
                            self.showRejectAlert = true
                        }
                    } else {
                        self.vm.onAuditClick(state.0)
                    }
                }
            }
            Button("取消", role: .cancel){}
        }
        .alert("确定拒绝这首歌吗？", isPresented: self.$showRejectAlert){
            Button("拒绝", role: .destructive){
                self.vm.onAuditClick(2)
            }
            Button("取消", role: .cancel){}
        } message: {
            Text("拒绝之后所有人从曲库都搜索不到这首歌,已经在歌单里的不受影响")
        }
        .confirmationDialog("谁可以听", isPresented: self.$showVisibilityPicker, titleVisibility: .visible){
            Button("仅自己可见"){
                self.vm.onVisibilityClick(false)
            }
            Button("公开"){
                self.vm.onVisibilityClick(true)
            }
            Button("取消", role: .cancel){}
        } message: {
            Text("公开之后服务器上的其他人也能搜索和播放,请确认你有权公开这首歌")
        }
        .alert("确定从服务器删除这首歌吗？", isPresented: self.$showDeleteUploadAlert){
            Button("删除", role: .destructive){
                self.vm.onDeleteUploadClick{
                    self.dismiss()
                }
            }
            Button("取消", role: .cancel){}
        } message: {
            Text("所有人的歌单里都会移除这首歌,不能恢复")
        }
        .onAppear{

            //纠错页面返回时也刷新,信任会员的纠错直接生效
            self.vm.loadDetail()
        }
        .alert("确定从歌单删除这首歌吗？", isPresented: self.$showRemoveAlert){
            Button("删除", role: .destructive){
                self.vm.onRemoveClick{
                    self.dismiss()
                }
            }
            Button("取消", role: .cancel){}
        }
        .onReceive(NotificationCenter.default.publisher(for: EventName.MUSIC_CHANGE)){ _ in
            self.vm.updateLike()
        }
    }
}
