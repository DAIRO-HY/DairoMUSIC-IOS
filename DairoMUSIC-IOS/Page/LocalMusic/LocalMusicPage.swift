//
//  LocalMusicPage.swift
//  DairoMUSIC-IOS
//
//  Created by zhoulq on 2026/12/03.
//

import SwiftUI
import UniformTypeIdentifiers
import DairoUI_IOS

/// 本地音乐,从"文件"导入歌曲,没有登录时也可以播放
struct LocalMusicPage: View {

    @ObservedObject private var player = PlayerManager.shared

    @State private var musicList = LocalMusicStore.list

    /// 显示系统的文件选择
    @State private var showImporter = false

    /// 是否正在导入
    @State private var isImporting = false

    /// 显示全部添加到歌单的选择
    @State private var showFavoritePicker = false

    /// 要显示详情的歌曲
    @State private var infoMusic: MusicModel?

    /// 要删除的歌曲
    @State private var deleteMusic: MusicModel?

    /// 显示播放页面
    @State private var showPlaying = false

    var body: some View {
        List{
            if self.musicList.isEmpty{
                Text("点击右上角的+,从「文件」里选择歌曲\n支持mp3、m4a、aac、wav、flac")
                    .multilineTextAlignment(.center)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
                    .listRowSeparator(.hidden)
            }
            ForEach(Array(self.musicList.enumerated()), id: \.element.id){ i, music in
                MusicItemView(music, isPlaying: self.player.favoriteId == FavoriteId.LOCAL && self.player.music?.id == music.id){
                    self.infoMusic = music
                }
                .onTapGesture {
                    PlayerManager.shared.prepareAndPlay(self.musicList, index: i, favoriteId: FavoriteId.LOCAL)
                    self.showPlaying = true
                }
                .swipeActions(edge: .trailing){
                    Button("删除", role: .destructive){
                        self.deleteMusic = music
                    }
                }
            }
        }
        .listStyle(.plain)
        .overlay{
            if self.isImporting{
                ProgressView()
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0){
            MiniPlayerBar(showPlaying: self.$showPlaying).padding(.horizontal).padding(.bottom, 4)
        }
        .navigationTitle("本地音乐")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar{
            ToolbarItemGroup(placement: .navigationBarTrailing){
                if SettingStore.isLogin && !self.musicList.isEmpty{
                    Button(action: {
                        self.showFavoritePicker = true
                    }){
                        Image(systemName: "text.badge.plus")
                    }
                    .accessibilityLabel("全部添加到歌单")
                }
                Button(action: {
                    self.showImporter = true
                }){
                    Image(systemName: "plus")
                }
                .disabled(self.isImporting)
                .accessibilityLabel("导入歌曲")
            }
        }
        .fileImporter(isPresented: self.$showImporter, allowedContentTypes: [.audio], allowsMultipleSelection: true){ result in
            if case .success(let urls) = result{
                self.importFiles(urls)
            }
        }
        //弹出的页面用RootView包起来,Toast和Loading显示在弹出的页面上
        .sheet(item: self.$infoMusic){ music in
            RootView{
                MusicInfoPage(music, favoriteId: nil)
            }
        }
        .confirmationDialog("全部添加到歌单", isPresented: self.$showFavoritePicker, titleVisibility: .visible){
            ForEach(FavoriteStore.list, id: \.id){ favorite in
                Button(favorite.name){
                    LocalSyncUtil.add(self.musicList, favoriteId: favorite.id){
                        Toast.show("已添加到「\(favorite.name)」")
                    }
                }
            }
            Button("取消", role: .cancel){}
        }
        .alert("确定删除「\(self.deleteMusic?.nameText ?? "")」吗？", isPresented: Binding(get: { self.deleteMusic != nil }, set: { if !$0 { self.deleteMusic = nil } })){
            Button("删除", role: .destructive){
                if let music = self.deleteMusic{
                    LocalMusicStore.delete(music)
                }
            }
            Button("取消", role: .cancel){}
        } message: {
            Text("会删除App里保存的文件,已经同步到服务器的不受影响")
        }
        .onReceive(NotificationCenter.default.publisher(for: EventName.MUSIC_CHANGE)){ _ in
            self.musicList = LocalMusicStore.list
        }
    }

    /// 导入选择的文件
    private func importFiles(_ urls: [URL]) {
        self.isImporting = true
        Task{ @MainActor in
            let failCount = await LocalMusicStore.importFiles(urls)
            self.isImporting = false
            Toast.show(failCount == 0 ? "导入成功" : "\(failCount)个文件不能导入,可能是格式不支持或者有版权保护")
        }
    }
}
