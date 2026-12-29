import CoreGraphics

/// 系统自带简体双拼的特征，除输入法 ID 外都是实测值。macOS 更新后识别或定位不准时，先核对这里。
enum SystemIME {
    static let shuangpinID = "com.apple.inputmethod.SCIM.Shuangpin"

    /// 候选词窗口的层级和尺寸范围。展开后更高，所以放宽高度。
    static let candidateLayer = 20
    static let candidateWidths: ClosedRange<CGFloat> = 100...900
    static let candidateHeights: ClosedRange<CGFloat> = 20...400
    /// 候选词窗口收起时的尺寸
    static let candidateSize = CGSize(width: 397, height: 28)
    /// 候选词窗口与光标行的间距
    static let candidateGap: CGFloat = 6
}
