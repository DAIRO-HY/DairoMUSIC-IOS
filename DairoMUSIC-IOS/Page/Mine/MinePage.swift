//
//  MinePage.swift
//  DairoMUSIC-IOS
//
//  Created by zhoulq on 2026/11/07.
//

import SwiftUI
import DairoFileSDK
import DairoUI_IOS

struct MinePage: View {

    ///主题选择数据
    private let themeData = [
        SettingPickerData("跟随系统",ThemeMode.system.rawValue),
        SettingPickerData("明亮模式",ThemeMode.light.rawValue),
        SettingPickerData("黑暗模式",ThemeMode.dark.rawValue)
    ]

    ///音质选择数据,非VIP只能听标准音质,其他音质显示VIP标记
    private var bitRateData: [SettingPickerData<Int>] {
        let vip = self.config.isVipLimited ? "(VIP)" : ""
        return [
            SettingPickerData("标准(128K)",SettingStore.BIT_RATE_STANDARD),
            SettingPickerData("超高品质(320K)" + vip,320),
            SettingPickerData("无损" + vip,SettingStore.BIT_RATE_LOSSLESS)
        ]
    }

    /// 选中的播放音质,非VIP只能听标准音质,显示标准;自己设置的音质保留,开通VIP之后恢复显示
    private var bitRateValue: Binding<Int> {
        return Binding(get: {
            self.config.isVipLimited ? SettingStore.BIT_RATE_STANDARD : self.vm.bitRate
        }, set: {
            if !self.config.isVipLimited{
                self.vm.bitRate = $0
            }
        })
    }

    /// VIP状态
    @ObservedObject private var config = ServerConfig.shared

    //视图模型
    @StateObject private var vm = MineViewModel()

    //主题设置值
    @AppStorage(ThemeMode.storageKey) private var theme = ThemeMode.system.rawValue

    /// 播放页环形波形的样式
    @AppStorage(SettingStore.KEY_PLAYING_WAVE_STYLE) private var waveStyle = PlayingWaveStyle.bars.rawValue



    /// 本地歌曲添加到歌单时的同步方式
    @AppStorage(SettingStore.KEY_LOCAL_SYNC_MODE) private var localSyncMode = LocalSyncMode.ask.rawValue

    /// 定时停止播放
    @ObservedObject private var sleepTimer = SleepTimer.shared

    /// 显示自定义停止时间的选择
    @State private var showSleepTimeCustom = false

    /// 选择自定义之前的定时时长,取消选择时恢复
    @State private var sleepMinutesBeforeCustom = 0

    /// 显示退出登录确认框
    @State private var showLogoutAlert = false

    var body: some View {
        NavigationView{
            SettingStack(embedInNavigationStack: false){
                //页面没有上下边距,账号信息紧贴状态栏下面
                SettingPage(verticalPadding: 0){

                    //账号信息占满整个顶部,包括状态栏,没有圆角和左右边距;背景往上延伸到状态栏,下拉时也不露出底色
                    SettingCustomView{
                        NavigationLink(destination: AccountListPage()){
                            self.topLogoView
                        }
                        .buttonStyle(.row)
                        .background(Color(uiColor: .secondarySystemGroupedBackground).padding(.top, -1000))
                    }
                    SettingGroup{
                        SettingNavigationLink("个人资料",tip: self.vm.user?.isTemp == true ? "未绑定邮箱" : "昵称、头像"){
                            ProfilePage().anyView
                        }.icon("person.crop.circle.fill", backgroundColor: Color.blue)

                        //VIP功能没有生效(后台没有开启等)时不显示
                        if let vip = self.config.vip, vip.enable{
                            SettingNavigationLink("VIP会员",tip: vip.statusText){
                                VipRedeemPage().anyView
                            }.icon("crown.fill", backgroundColor: Color.yellow)
                        }
                        if self.vm.user?.isTemp == false{
                            SettingNavigationLink("修改密码"){
                                ModifyPwdPage().anyView
                            }.icon("lock.rotation", backgroundColor: Color.orange)
                        }
                    }
                    SettingGroup(footer: self.sleepTimerFooter){
                        SettingPicker("定时停止播放", data: SleepTimer.OPTIONS, value: self.$sleepTimer.minutes){
                            if $0 == SleepTimer.CUSTOM{

                                //选项页面返回之后再弹出时间选择
                                self.sleepMinutesBeforeCustom = self.sleepTimer.minutes
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5){
                                    self.showSleepTimeCustom = true
                                }
                                return true
                            }
                            self.sleepTimer.start(minutes: $0)
                            return true
                        }
                        .icon("moon.zzz.fill", backgroundColor: Color.purple)
                        if self.sleepTimer.endDate != nil{
                            SettingToggle(title: "播完整首歌再停止", isOn: self.$sleepTimer.isWaitSongEnd)
                        }
                    }
                    SettingGroup{
                        SettingPicker("播放音质",data: self.bitRateData, value: self.bitRateValue, changeFunc: self.vm.onBitRateChange)
                            .icon("waveform", backgroundColor: Color.theme)
                        SettingNavigationLink("播放页波形", tip: (PlayingWaveStyle(rawValue: self.waveStyle) ?? .bars).label){
                            PlayingWaveSettingPage().anyView
                        }
                        .icon("waveform.circle.fill", backgroundColor: Color.purple)
                        SettingPicker("本地歌曲加入歌单时", data: LocalSyncMode.allCases.map{ SettingPickerData($0.label, $0.rawValue) }, value: self.$localSyncMode)
                            .icon("arrow.up.circle.fill", backgroundColor: Color.green)
                        SettingNavigationLink("缓存管理",tip: "歌曲、视频和图片缓存"){
                            CachePage().anyView
                        }.icon("internaldrive.fill", backgroundColor: Color.indigo)
                        SettingPicker("切换主题",data: self.themeData, value: self.$theme)
                            .icon("paintbrush.fill", backgroundColor: Color.red)
                    }
                    SettingGroup{
                        SettingNavigationLink("意见反馈"){
                            FeedbackPage().anyView
                        }.icon("square.and.pencil", backgroundColor: Color.green)
                        SettingNavigationLink("关于"){
                            AboutPage().anyView
                        }.icon("info.circle.fill", backgroundColor: Color.gray)

                        //临时调试入口:排查后台放久之后本机HTTP服务失效的问题,找到原因之后删除
                        //if let sdk = try? FileSdkUtil.get(){
                        //    SettingNavigationLink("SDK调试"){
                        //        FileSdkDebugView(sdk: sdk).anyView
                        //    }.icon("ladybug.fill", backgroundColor: Color.gray)
                        //}
                    }
                    SettingGroup{
                        SettingButtonSingle("退出登录"){
                            self.showLogoutAlert = true
                        }
                    }

                    //页面没有下边距,最后留出和分组之间一样的距离(分组间距20)
                    SettingCustomView{
                        Color.clear.frame(height: 0)
                    }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0){
                HomeTabView(.MINE_PAGE)
            }
            .navigationTitle("我的")
            .navigationBarHidden(true)
            .onAppear(perform: self.vm.loadUser)
            .sheet(isPresented: self.$showSleepTimeCustom){
                SleepTimeCustomPage{ time in
                    if let time{
                        self.sleepTimer.start(until: time)
                    } else {
                        self.sleepTimer.minutes = self.sleepMinutesBeforeCustom
                    }
                }
                .presentationDetents([.medium])
            }
            .alert("确定退出登录吗？", isPresented: self.$showLogoutAlert){
                Button("退出", role: .destructive, action: self.vm.onLogoutClick)
                Button("取消", role: .cancel){}
            }
        }
        //iPad上默认是左右分栏,这里要全屏显示
        .navigationViewStyle(.stack)
    }

    /// 定时停止播放的说明
    private var sleepTimerFooter: String? {
        if self.sleepTimer.isWaitingSongEnd{
            return "定时时间已到,当前歌曲播放结束之后停止"
        }
        guard let endDate = self.sleepTimer.endDate else{
            return nil
        }
        return "将在" + SleepTimeCustomPage.format(endDate) + "停止播放"
    }

    /// 服务器地址,后面加上播放次数(旧版服务器没有播放次数,0次时也不显示)
    private var serverText: String {
        let domain = self.vm.account?.domain ?? ""
        guard let count = self.vm.user?.playCount, count > 0 else{
            return domain
        }
        return domain + " · 已播放" + count.formatted() + "次"
    }

    /// 顶部头像部分视图
    private var topLogoView: some View {
        HStack {
            UserAvatar(self.vm.user?.logo, size: 50)
            VStack(alignment: .leading, spacing: 2){
                HStack(spacing: 4){
                    Text(self.vm.displayName)
                        .foregroundColor(.primary)
                        .font(.title3)
                        .lineLimit(1)
                    if self.config.vip?.enable == true && self.config.vip?.isVip == true{
                        Text("VIP").font(.caption2).bold().foregroundColor(.orange)
                            .padding(.horizontal, 4)
                            .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color.orange, lineWidth: 0.5))
                    }
                    if self.vm.user?.isTemp == true && self.vm.displayName != "临时会员"{
                        Text("临时会员").font(.caption2).foregroundColor(.secondary)
                            .padding(.horizontal, 4)
                            .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color.secondary, lineWidth: 0.5))
                    }
                }
                Text(self.serverText)
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 6)
            Image(systemName: "chevron.forward").foregroundColor(.secondary)
        }
        .padding(.horizontal)
        .padding(.vertical, 12)
    }
}

#Preview {
    MinePage()
}
