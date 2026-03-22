//
//  ContentView.swift
//  Path
//
//  Created by i on 2026/3/22.
//

import CoreLocation
import MapKit
import SwiftUI

struct ContentView: View {
    @AppStorage("useCorrectedCoordinatesInDebug") private var useCorrectedCoordinatesInDebug = true
    @Environment(\.scenePhase) private var scenePhase
    @State private var appModel = AppModel()
    @State private var selectedDay: Date?
    @State private var mapCameraPosition: MapCameraPosition = .automatic
    @State private var isDebugModeEnabled = false
    @State private var sharedRoute: RouteShareDocument?
    @State private var previewingRouteVideo: RouteShareDocument?
    @State private var isExportingVideo = false

    private let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日"
        return formatter
    }()

    private let dateTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter
    }()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    statusCard
                    daySelector
                    routeMapCard
                    summaryCard
                    if isDebugModeEnabled {
                        debugCard
                    }
                }
                .padding(20)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("轨迹定位")
            .sheet(item: $sharedRoute) { document in
                ShareSheet(items: [document.url])
            }
            .sheet(item: $previewingRouteVideo) { document in
                RouteVideoPreview(document: document) {
                    sharedRoute = document
                }
            }
            .simultaneousGesture(
                TapGesture(count: 5).onEnded {
                    isDebugModeEnabled.toggle()
                }
            )
            .onAppear {
                syncSelectedDay()
                focusMapOnLaunch()
            }
            .onChange(of: appModel.trackStore.availableDays) { _, _ in
                syncSelectedDay()
                updateMapCamera()
            }
            .onChange(of: selectedDay) { _, _ in
                updateMapCamera()
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .active {
                    appModel.locationTracker.refreshAuthorization()
                } else if newPhase == .inactive || newPhase == .background {
                    appModel.trackStore.persistCurrentState()
                }
            }
        }
    }

    private var availableDays: [Date] {
        appModel.trackStore.availableDays
    }

    private var selectedRoute: DayRoute {
        appModel.trackStore.route(for: selectedDay ?? .now)
    }

    private var displayedRouteCoordinates: [CLLocationCoordinate2D] {
        selectedRoute.samples.map { displayedCoordinate(for: $0.coordinate) }
    }

    private var timeBucketLegend: [(title: String, color: Color)] {
        [
            ("0时", hourBaseColor(for: 0)),
            ("6时", hourBaseColor(for: 6)),
            ("12时", hourBaseColor(for: 12)),
            ("18时", hourBaseColor(for: 18))
        ]
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("定位状态")
                .font(.headline)

            Label(authorizationText, systemImage: "location")
                .foregroundStyle(.primary)

            Label(trackingText, systemImage: appModel.locationTracker.isTrackingEnabled ? "record.circle.fill" : "pause.circle")
                .foregroundStyle(appModel.locationTracker.isTrackingEnabled ? .red : .secondary)

            Label("每天自动保存已开启", systemImage: "externaldrive.badge.checkmark")
                .foregroundStyle(.secondary)

            if let location = appModel.locationTracker.currentLocation {
                Text("最新位置：\(location.coordinate.latitude.formatted(.number.precision(.fractionLength(5))))，\(location.coordinate.longitude.formatted(.number.precision(.fractionLength(5))))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            if isDebugModeEnabled, let location = appModel.locationTracker.currentLocation {
                Text("地图坐标：\(displayedCoordinate(for: location.coordinate).latitude.formatted(.number.precision(.fractionLength(5))))，\(displayedCoordinate(for: location.coordinate).longitude.formatted(.number.precision(.fractionLength(5))))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            if let latestPoint = selectedRoute.samples.last {
                Text("最新采样：\(dateTimeFormatter.string(from: latestPoint.timestamp))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            if let errorMessage = appModel.locationTracker.lastErrorMessage ?? appModel.trackStore.lastErrorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }

            HStack(spacing: 12) {
                Button("请求定位权限") {
                    appModel.locationTracker.requestAuthorization()
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("requestAuthorizationButton")

                Button(appModel.locationTracker.isTrackingEnabled ? "停止记录" : "开始记录") {
                    appModel.locationTracker.toggleTracking()
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("toggleTrackingButton")
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityIdentifier("statusCard")
    }

    private var daySelector: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("每天轨迹")
                .font(.headline)

            if availableDays.isEmpty {
                Text("还没有轨迹数据。开始记录后会按天展示运行轨迹。")
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("emptyRouteMessage")
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(availableDays, id: \.self) { day in
                            Button(dayFormatter.string(from: day)) {
                                selectedDay = day
                            }
                            .buttonStyle(.plain)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(isSelected(day: day) ? Color.accentColor : Color(.secondarySystemBackground))
                            )
                            .foregroundStyle(isSelected(day: day) ? Color.white : Color.primary)
                            .accessibilityIdentifier("day-\(day.accessibilityKey)")
                        }
                    }
                }
            }
        }
    }

    private var routeMapCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("轨迹地图")
                    .font(.headline)

                Spacer()

                Button("当前位置") {
                    centerMapOnCurrentLocation()
                }
                .buttonStyle(.bordered)
                .disabled(appModel.locationTracker.currentLocation?.isRecordableLocation != true)
                .accessibilityIdentifier("centerOnCurrentLocationButton")
            }

            Map(position: $mapCameraPosition) {
                ForEach(routeSegments) { segment in
                    MapPolyline(coordinates: segment.coordinates)
                        .stroke(segment.color, lineWidth: 5)
                }

                if let first = selectedRoute.samples.first {
                    Marker("起点", coordinate: displayedCoordinate(for: first.coordinate))
                        .tint(.green)
                }

                if let last = selectedRoute.samples.last {
                    Marker("终点", coordinate: displayedCoordinate(for: last.coordinate))
                        .tint(.red)
                }

                if let currentLocation = appModel.locationTracker.currentLocation, currentLocation.isRecordableLocation {
                    Annotation(coordinate: displayedCoordinate(for: currentLocation.coordinate), anchor: .bottom) {
                        VStack(spacing: 4) {
                            ZStack {
                                Circle()
                                    .fill(Color.blue.opacity(0.18))
                                    .frame(width: 28, height: 28)
                                Circle()
                                    .fill(Color.blue)
                                    .frame(width: 14, height: 14)
                                    .overlay(
                                        Circle()
                                            .stroke(Color.white, lineWidth: 3)
                                    )
                            }

                            Text("当前位置")
                                .font(.caption2)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(.ultraThinMaterial, in: Capsule())
                        }
                    } label: {
                        Text("当前位置")
                    }
                }
            }
            .mapStyle(.standard(elevation: .realistic))
            .frame(height: 320)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .accessibilityIdentifier("routeMap")

            if !routeSegments.isEmpty {
                HStack(spacing: 12) {
                    ForEach(timeBucketLegend, id: \.title) { item in
                        HStack(spacing: 6) {
                            Circle()
                                .fill(item.color)
                                .frame(width: 10, height: 10)
                            Text(item.title)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("当日摘要")
                .font(.headline)

            HStack {
                Text("轨迹日期")
                    .foregroundStyle(.secondary)
                Spacer()
                Text(selectedDay.map(dayFormatter.string(from:)) ?? "今天")
                    .fontWeight(.medium)
                    .accessibilityIdentifier("summary-date-value")
            }

            HStack {
                Text("采样点数")
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(selectedRoute.samples.count)")
                    .fontWeight(.medium)
                    .accessibilityIdentifier("summary-point-count-value")
            }

            summaryRow(title: "运行时长", value: durationText(for: selectedRoute.duration))
            summaryRow(title: "轨迹距离", value: Measurement(value: selectedRoute.distance / 1000, unit: UnitLength.kilometers).formatted(.measurement(width: .abbreviated, usage: .road)))

            if let first = selectedRoute.samples.first, let last = selectedRoute.samples.last {
                summaryRow(title: "开始时间", value: dateTimeFormatter.string(from: first.timestamp))
                summaryRow(title: "结束时间", value: dateTimeFormatter.string(from: last.timestamp))
            }

            Button(role: .destructive) {
                deleteSelectedDayRoute()
            } label: {
                Text("删除当天轨迹")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(selectedRoute.samples.isEmpty)
            .accessibilityIdentifier("deleteSelectedDayRouteButton")

            Button {
                shareSelectedRoute()
            } label: {
                Text("分享当前轨迹")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(selectedRoute.samples.isEmpty)
            .accessibilityIdentifier("shareSelectedRouteButton")

            Button {
                exportAndShareRouteVideo()
            } label: {
                Text(isExportingVideo ? "正在生成轨迹视频..." : "分享轨迹视频")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(selectedRoute.samples.isEmpty || isExportingVideo)
            .accessibilityIdentifier("shareRouteVideoButton")
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityIdentifier("summaryCard")
    }

    private var debugCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Debug 模式")
                .font(.headline)

            Text("用于快速生成测试轨迹，验证轨迹绘制和按天查看。")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Toggle("显示纠偏后坐标", isOn: $useCorrectedCoordinatesInDebug)
                .accessibilityIdentifier("toggleCoordinateCorrectionButton")

            Text(useCorrectedCoordinatesInDebug ? "当前显示：纠偏后坐标" : "当前显示：原始坐标")
                .font(.footnote)
                .foregroundStyle(.secondary)

            Button("生成测试轨迹") {
                appModel.trackStore.generateDebugRoute(around: appModel.locationTracker.currentLocation?.coordinate)
                syncSelectedDay()
                updateMapCamera()
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("generateDebugRouteButton")
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityIdentifier("debugCard")
    }

    private func summaryRow(title: String, value: String) -> some View {
        HStack {
            Text(title)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .fontWeight(.medium)
        }
    }

    private func syncSelectedDay() {
        guard let firstDay = availableDays.first else {
            selectedDay = calendar.startOfDay(for: .now)
            return
        }

        if let selectedDay, availableDays.contains(where: { calendar.isDate($0, inSameDayAs: selectedDay) }) {
            return
        }

        self.selectedDay = firstDay
    }

    private func updateMapCamera() {
        mapCameraPosition = .region(region(for: displayedRouteCoordinates))
    }

    private func focusMapOnLaunch() {
        if appModel.locationTracker.currentLocation?.isRecordableLocation == true {
            centerMapOnCurrentLocation()
        } else {
            updateMapCamera()
        }
    }

    private func centerMapOnCurrentLocation() {
        guard let location = appModel.locationTracker.currentLocation, location.isRecordableLocation else {
            return
        }

        mapCameraPosition = .region(
            MKCoordinateRegion(
                center: displayedCoordinate(for: location.coordinate),
                span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)
            )
        )
    }

    private func deleteSelectedDayRoute() {
        let day = selectedDay ?? .now
        appModel.trackStore.deleteRoute(for: day)
        syncSelectedDay()
        updateMapCamera()
    }

    private func shareSelectedRoute() {
        guard !selectedRoute.samples.isEmpty else {
            return
        }

        do {
            sharedRoute = try RouteShareExporter.export(route: selectedRoute)
        } catch {
            appModel.trackStore.setErrorMessage("轨迹分享文件生成失败：\(error.localizedDescription)")
        }
    }

    private func exportAndShareRouteVideo() {
        guard !selectedRoute.samples.isEmpty, !isExportingVideo else {
            return
        }

        isExportingVideo = true
        appModel.trackStore.setErrorMessage(nil)

        let route = selectedRoute
        let coordinates = displayedRouteCoordinates

        Task {
            do {
                let document = try await RouteVideoExporter.export(route: route, coordinates: coordinates)
                await MainActor.run {
                    previewingRouteVideo = document
                    isExportingVideo = false
                }
            } catch {
                await MainActor.run {
                    appModel.trackStore.setErrorMessage("轨迹视频生成失败：\(error.localizedDescription)")
                    isExportingVideo = false
                }
            }
        }
    }

    private func displayedCoordinate(for coordinate: CLLocationCoordinate2D) -> CLLocationCoordinate2D {
        guard useCorrectedCoordinatesInDebug else {
            return coordinate
        }

        return CoordinateTransform.wgs84ToGCJ02(coordinate)
    }

    private var routeSegments: [RouteSegment] {
        guard selectedRoute.samples.count > 1 else {
            return []
        }

        return zip(selectedRoute.samples, selectedRoute.samples.dropFirst()).map { start, end in
            RouteSegment(
                coordinates: [
                    displayedCoordinate(for: start.coordinate),
                    displayedCoordinate(for: end.coordinate)
                ],
                color: color(for: start.timestamp)
            )
        }
    }

    private func color(for timestamp: Date) -> Color {
        let hour = calendar.component(.hour, from: timestamp)
        let minute = calendar.component(.minute, from: timestamp)
        return hourBaseColor(for: hour).opacity(minuteOpacity(for: minute))
    }

    private func hourBaseColor(for hour: Int) -> Color {
        let normalizedHour = max(0, min(hour, 23))
        let hue = Double(normalizedHour) / 24.0
        return Color(hue: hue, saturation: 0.82, brightness: 0.92)
    }

    private func minuteOpacity(for minute: Int) -> Double {
        let normalizedMinute = max(0, min(minute, 59))
        return 0.35 + (Double(normalizedMinute) / 59.0) * 0.65
    }

    private func region(for coordinates: [CLLocationCoordinate2D]) -> MKCoordinateRegion {
        guard !coordinates.isEmpty else {
            return selectedRoute.region
        }

        let latitudes = coordinates.map(\.latitude)
        let longitudes = coordinates.map(\.longitude)
        let minLatitude = latitudes.min() ?? 0
        let maxLatitude = latitudes.max() ?? 0
        let minLongitude = longitudes.min() ?? 0
        let maxLongitude = longitudes.max() ?? 0

        return MKCoordinateRegion(
            center: CLLocationCoordinate2D(
                latitude: (minLatitude + maxLatitude) / 2,
                longitude: (minLongitude + maxLongitude) / 2
            ),
            span: MKCoordinateSpan(
                latitudeDelta: max((maxLatitude - minLatitude) * 1.6, 0.01),
                longitudeDelta: max((maxLongitude - minLongitude) * 1.6, 0.01)
            )
        )
    }

    private func isSelected(day: Date) -> Bool {
        guard let selectedDay else {
            return false
        }

        return calendar.isDate(day, inSameDayAs: selectedDay)
    }

    private var authorizationText: String {
        switch appModel.locationTracker.authorizationStatus {
        case .authorizedAlways:
            return "定位权限：始终允许"
        case .authorizedWhenInUse:
            return "定位权限：使用 App 期间允许"
        case .denied:
            return "定位权限：已拒绝"
        case .restricted:
            return "定位权限：受限制"
        case .notDetermined:
            return "定位权限：未请求"
        @unknown default:
            return "定位权限：未知"
        }
    }

    private var trackingText: String {
        appModel.locationTracker.isTrackingEnabled ? "后台轨迹记录已开启" : "后台轨迹记录未开启"
    }

    private func durationText(for duration: TimeInterval) -> String {
        guard duration > 0 else {
            return "不足 1 分钟"
        }

        return Duration.seconds(duration).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }

    private var calendar: Calendar {
        Calendar.current
    }
}

private struct RouteSegment: Identifiable {
    let id = UUID()
    let coordinates: [CLLocationCoordinate2D]
    let color: Color
}

private extension Date {
    var accessibilityKey: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: self)
    }
}

private extension CLLocation {
    var isRecordableLocation: Bool {
        guard horizontalAccuracy > 0, horizontalAccuracy <= 65 else {
            return false
        }

        guard abs(timestamp.timeIntervalSinceNow) <= 15 else {
            return false
        }

        return CLLocationCoordinate2DIsValid(coordinate)
    }
}

private struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

#Preview {
    ContentView()
}
