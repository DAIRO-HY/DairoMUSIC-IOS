//
//  LocalSyncPage.swift
//  DairoMUSIC-IOS
//
//  Created by zhoulq on 2026/12/03.
//

import SwiftUI

/// 本地歌曲添加到歌单时,询问是否同步到服务器、是否公开
struct LocalSyncPage: View {

    /// 要添加的歌曲
    let musics: [MusicModel]

    /// 是否可以选择只保存在本机
    let canLocalOnly: Bool

    /// 选择之后的回调,关闭时为nil
    let onSelect: (_ mode: LocalSyncMode?) -> Void

    /// 是否公开
    @State private var isPublic = false

    /// 下次不再提示
    @State private var isRemember = false

    var body: some View {
        ScrollView{
            VStack(alignment: .leading, spacing: 16){
                HStack{
                    Text("同步到服务器？").font(.title3).bold()
                    Spacer()
                    Button(action: {
                        self.onSelect(nil)
                    }){
                        Image(systemName: "xmark.circle.fill").font(.title2).foregroundColor(.secondary)
                    }
                    .accessibilityLabel("关闭")
                }
                Text(self.message).font(.subheadline).foregroundColor(.secondary)
                VStack(spacing: 0){
                    self.option("仅自己可见", "其他人在App里搜索不到,也不能播放", isSelected: !self.isPublic){
                        self.isPublic = false
                    }
                    Divider().padding(.leading)
                    self.option("公开", "服务器上的其他人也能搜索和播放", isSelected: self.isPublic){
                        self.isPublic = true
                    }
                }
                .background(Color(uiColor: .secondarySystemGroupedBackground))
                .cornerRadius(12)
                if self.isPublic{
                    Text("请确认你有权公开这些歌曲").font(.footnote).foregroundColor(.orange)
                }
                if self.canLocalOnly{
                    Button(action: {
                        self.isRemember.toggle()
                    }){
                        Label("下次不再提示", systemImage: self.isRemember ? "checkmark.square.fill" : "square")
                            .font(.subheadline)
                    }
                    .foregroundColor(self.isRemember ? .theme : .secondary)
                    .accessibilityAddTraits(self.isRemember ? .isSelected : [])
                }
                HStack(spacing: 12){
                    if self.canLocalOnly{
                        Button(action: {
                            self.select(.localOnly)
                        }){
                            Text("只保存在本机").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                    Button(action: {
                        self.select(self.isPublic ? .uploadPublic : .uploadPrivate)
                    }){
                        Text("同步").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.theme)
                }
                .controlSize(.large)
            }
            .padding(20)
        }
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
    }

    /// 说明
    private var message: String {
        let name = self.musics.count == 1 ? "《" + (self.musics.first?.nameText ?? "") + "》" : "\(self.musics.count)首歌曲"
        return name + "将上传到：" + SettingStore.domainNotNull
    }

    /// 一个选项
    private func option(_ title: String, _ detail: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action){
            HStack{
                VStack(alignment: .leading, spacing: 2){
                    Text(title).foregroundColor(.primary)
                    Text(detail).font(.footnote).foregroundColor(.secondary)
                }
                Spacer()
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(isSelected ? .theme : .secondary)
            }
            .padding()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// 选择,勾选了"下次不再提示"时记住
    private func select(_ mode: LocalSyncMode) {
        if self.isRemember{
            UserDefaults.standard.set(mode.rawValue, forKey: SettingStore.KEY_LOCAL_SYNC_MODE)
        }
        self.onSelect(mode)
    }
}
