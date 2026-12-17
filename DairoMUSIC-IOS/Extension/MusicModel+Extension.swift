//
//  MusicModel+Extension.swift
//  DairoMUSIC-IOS
//
//  Created by zhoulq on 2026/11/07.
//

/// sheet(item:)等需要Identifiable,使用歌曲ID
extension MusicModel: Identifiable {}

extension MusicModel {

    /// 是否本地歌曲
    var isLocal: Bool {
        return self.id < 0
    }

    /// 显示的歌名
    var nameText: String {
        return self.name ?? "未知歌曲"
    }

    /// 显示的歌手
    var artistText: String {
        return self.artist ?? "未知歌手"
    }

    /// 歌手和专辑
    var artistAlbumText: String {
        guard let album = self.album, !album.isEmpty else{
            return self.artistText
        }
        return self.artistText + " - " + album
    }

    /// 是否同一首歌,采集平台的歌曲ID为0,用采集参数判断
    func isSameMusic(_ other: MusicModel) -> Bool {
        if self.id != 0 || other.id != 0{
            return self.id == other.id
        }
        return self.collect?.platform == other.collect?.platform && self.collect?.extra == other.collect?.extra
    }

    /// 是否已经采集完成,有歌曲文件
    var hasFile: Bool {
        return !(self.files ?? []).isEmpty
    }

    /// 音质最高的文件,还没有采集完成时为nil
    var maxQualityFile: MusicFileModel? {
        return self.files?.max{ $0.isLowerQuality(than: $1) }
    }

    /// 可以在线播放、下载的文件,按音质从低到高排序
    /// 只从有播放地址的文件里选;非VIP只能用最低音质(标准音质),歌单等本地缓存的歌曲信息可能是VIP到期之前获取的,这里也要限制
    var playableFiles: [MusicFileModel] {
        let files = (self.files ?? []).filter{ $0.url != nil }.sorted{ $0.isLowerQuality(than: $1) }
        return ServerConfig.shared.isVipLimited ? Array(files.prefix(1)) : files
    }

    /// 下载选项里列出的文件:有播放地址的,和非VIP时只有VIP才能下载的(显示VIP标记),按音质从低到高排序
    var downloadFiles: [MusicFileModel] {
        return (self.files ?? []).filter{ $0.url != nil || $0.vipOnly == true }.sorted{ $0.isLowerQuality(than: $1) }
    }

    /// 按目标音质选择歌曲文件:不超过目标音质的最高音质,所有文件都超过时选最低音质
    /// 无损文件按BIT_RATE_LOSSLESS比较,目标是无损时选无损文件,目标是其他音质时不会选到无损文件
    func file(bitRate target: Int) -> MusicFileModel? {
        let files = self.playableFiles
        return files.last{ $0.qualityRate <= target } ?? files.first
    }

    /// 按设置的播放音质选择的歌曲文件
    var settingFile: MusicFileModel? {
        return self.file(bitRate: SettingStore.bitRate)
    }

    /// 按文件ID找歌曲文件
    func file(id: Int64) -> MusicFileModel? {
        return self.files?.first{ $0.id == id }
    }

    /// 列表里使用的唯一标识,同一首歌在不同歌单里也算不同的条目
    var listId: String {
        if self.id != 0{
            return "\(self.id)-\(self.favoriteId ?? 0)"
        }
        return "\(self.collect?.platform ?? "")-\(self.collect?.extra ?? "")"
    }
}

extension MusicFileModel {

    /// 无损格式,m4a可能是ALAC也可能是AAC,服务器没有编码信息,不算无损
    private static let LOSSLESS_FORMATS: Set<String> = ["flac", "wav", "ape"]

    /// 是否无损,按格式判断(服务器存的是真实比特率,无损文件的比特率不固定)
    var isLossless: Bool {
        return MusicFileModel.LOSSLESS_FORMATS.contains(self.format.lowercased())
    }

    /// 比较音质用的比特率:无损文件为BIT_RATE_LOSSLESS,其他为比特率
    var qualityRate: Int {
        return self.isLossless ? SettingStore.BIT_RATE_LOSSLESS : (self.bitRate ?? 0)
    }

    /// 音质是否比另一个文件低,比较音质相同时(都是无损)按比特率比较
    func isLowerQuality(than other: MusicFileModel) -> Bool {
        if self.qualityRate != other.qualityRate{
            return self.qualityRate < other.qualityRate
        }
        return (self.bitRate ?? 0) < (other.bitRate ?? 0)
    }

    /// 音质的文字说明
    var qualityText: String {
        if self.isLossless{
            return "无损"
        }
        guard let bitRate = self.bitRate, bitRate > 0 else{
            return "未知"
        }
        if bitRate >= 320{
            return "超高品质(\(bitRate)K)"
        }
        if bitRate > 128{
            return "高品质(\(bitRate)K)"
        }
        return "标准(\(bitRate)K)"
    }
}
