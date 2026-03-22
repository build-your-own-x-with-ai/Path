# Path

`Path` 是一个基于 SwiftUI、Core Location 和 MapKit 的 iOS 轨迹定位应用。

## Screenshot

![Path App Screenshot](docs/app-screenshot.png)

![path](docs/path.png)

## Features

- 后台持续记录定位轨迹
- 按天查看轨迹
- 地图显示当前位置、起点、终点和轨迹线
- 轨迹按时间着色
- 支持删除当天轨迹
- 支持分享当天 GPX 轨迹
- 支持生成、预览和分享当天轨迹 MP4 视频
- Debug 模式支持生成测试轨迹和坐标纠偏对比

## Tech Stack

- SwiftUI
- Core Location
- MapKit
- AVFoundation
- AVKit

## Run

1. 在 Xcode 中打开 `Path.xcodeproj`
2. 为 App 开启定位权限
3. 运行到真机，开始记录轨迹
