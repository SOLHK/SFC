# 顺风账本 · SFC

为顺风车司机设计的原生 iPhone 账本。支持 iOS 16 及以上，使用 SwiftUI 和 Swift Charts，无第三方运行时依赖。

## 开始使用

在 [Releases](https://github.com/SOLHK/SFC/releases) 下载 `SFC-<版本号>-arm64-unsigned.ipa`，用自己的 iOS 签名工具签名安装。更新时沿用原来的签名团队和 App 标识，避免先卸载。卸载会移除本地账本，换机前请先核对同步结果。

- **记一单**　输入实收车费和订单里程，金额精确到分，里程精确到 0.01 公里。
- **记支出**　按个人支出或跑车支出选择类别，可加备注。
- **补记和修改**　点首页日期查看过去某天。点流水编辑，删除前需要确认。明细页可逐月查看并按类别筛选。
- **跑车净收入**　订单实收减去充电、加油、过路费和停车费。每公里收入等于订单实收除以订单总里程，不扣支出，不含未录入的空驶里程。
- **个人支出（1.0.2 起）**　早餐、中餐、晚餐、奶茶、咖啡和「其他」单独统计，保留在流水中，不扣减净收入，也不计入跑车收支趋势。已有的「其他」记录自动按个人支出重算，备注和类别不变。多台设备同步时，请在所有设备上更新后再使用新增类别，旧版无法读取含奶茶或咖啡类别的账本。
- **统计**　按周、月、年查看跑车收支趋势、跑车支出占比和个人支出明细。周一为一周的开始。

## 使用 iCloud 云盘

1. 在「文件」中进入 **iCloud 云盘**，新建私人文件夹，例如「顺风账本」。不要放在共享目录中。
2. 点首页右上角云朵 → **选择同步文件夹**，选择刚才的目录。选择「我的 iPhone」只会写入本机。
3. 在另一台设备上选择同一个目录。首次连接会合并双方已有账目。可以点击 **立即同步** 手动刷新。

账目先原子写入本地 Application Support 下的 `Ledger.json`。不连接文件夹也可离线使用。同步采用 [Apple 的目录授权与书签机制](https://developer.apple.com/documentation/uikit/providing-access-to-directories)，由 iCloud 云盘负责文件传输。App 保存、回到前台或手动同步时合并目录内的账目。**上次合并** 表示文件读写完成，云盘上传和另一台设备下载可能稍后完成。授权失效时重新选择同一文件夹。

每台设备维护一份 `SFC-<UUID>.json`。文件包含明文金额、里程、时间和备注，不要公开上传、改名或手工编辑。各设备按记录 ID 合并，同一笔编辑优先保留修订号高的版本，同一修订号再按修改时间及更改 ID 确定顺序。删除优先，保留删除标记防止记录复活。停止同步会保留本机和目录已有文件。同步也会传播删除，重要数据请另存独立备份。

## 构建与验证

在 Mac 上打开 `SFC.xcodeproj`，选择 SFC 和 iPhone 模拟器即可运行。真机调试请在 Signing & Capabilities 中选择自己的 Team 和可用的 Bundle ID。

```sh
swiftc SFC/Ledger.swift SFC/Store.swift Tests/main.swift -o /tmp/sfc-check
/tmp/sfc-check
```

[GitHub Actions](https://github.com/SOLHK/SFC/actions/workflows/ios.yml) 仅在源码、工程、测试或工作流变化时自动运行，也可以手动触发。默认检查账本和双端文件合并并构建 arm64 IPA。手动运行时勾选 screenshots 会单独验证模拟器界面，使用模拟数据，不重复打包。跨设备 iCloud 传输需在已登录 iCloud 的真机上验证。

## 设计参考

参考 [Expense Tracker iOS](https://github.com/gperretta/expense-tracker-ios) 的概览和分组流水、[Ledgerly](https://github.com/DMLayMan/Ledgerly) 的分类记账与同步思路。界面插画、图标、记账与目录合并逻辑为本项目独立实现。
