//
//  ProfilePage.swift
//  DairoMUSIC-IOS
//
//  Created by zhoulq on 2026/11/07.
//

import SwiftUI
import DairoUI_IOS

struct ProfilePage: View {

    @StateObject private var vm = ProfileViewModel()

    /// 显示图片选择器
    @State private var showImagePicker = false

    /// 显示注销账号的确认框
    @State private var showUnregisterAlert = false

    var body: some View {
        SettingStack(embedInNavigationStack: false) {
            SettingPage(title:"个人资料") {
                SettingCustomView{
                    Button(action:{
                        self.showImagePicker = true
                    }){
                        VStack(spacing: 8){
                            UserAvatar(self.vm.user?.logo, size: 80)
                            Text("更换头像").font(.footnote).foregroundColor(.secondary)
                        }
                        .padding(32)
                    }.frame(maxWidth: .infinity)
                }
                SettingGroup{
                    SettingTextField(title: "昵称", text: self.$vm.nick, placeholder: "请输入昵称")
                    if let name = self.vm.user?.name, !name.isEmpty{
                        SettingText(title: "用户名：" + name)
                    }
                    if let email = self.vm.user?.email, !email.isEmpty{
                        SettingText(title: "邮箱：" + email)
                    } else if self.vm.user != nil{

                        //临时会员和后台创建的只有用户名的会员都可以绑定邮箱
                        SettingNavigationLink("绑定邮箱",tip: self.vm.user?.isTemp == true ? "可用邮箱登录" : "用于找回密码"){
                            EmailCodePage(.bindEmail).anyView
                        }
                    }
                }
                SettingGroup{
                    SettingButtonSingle("保存昵称",action: self.vm.onSaveNickClick)
                }
                if self.vm.user != nil{
                    SettingGroup(footer: "注销之后歌单和仅自己可见的歌曲都会删除" + (self.vm.user?.email == nil ? "" : ",邮箱可以重新注册")){
                        SettingButtonSingle("注销账号"){
                            self.vm.unregisterPwd = ""
                            self.showUnregisterAlert = true
                        }
                    }
                }
            }
        }
        .sheet(isPresented: self.$showImagePicker) {
            SingleImagePicker(isPresented: self.$showImagePicker, onPick: self.vm.onAvatarPick)
        }
        .alert("注销账号", isPresented: self.$showUnregisterAlert){
            //临时会员没有密码
            if self.vm.user?.isTemp == false{
                SecureField("请输入密码", text: self.$vm.unregisterPwd)
            }
            Button("注销", role: .destructive, action: self.vm.onUnregisterClick)
            Button("取消", role: .cancel){}
        } message: {
            Text(self.vm.unregisterMessage)
        }
    }
}

#Preview {
    ProfilePage()
}
