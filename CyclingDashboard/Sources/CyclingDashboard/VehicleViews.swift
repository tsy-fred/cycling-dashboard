import SwiftUI

enum VehiclePage: String, Identifiable {
    case calendar = "骑行日历", bike = "我的单车"
    var id: String { rawValue }
}

struct CommuteCalendar: View {
    @Environment(DataStore.self) private var store
    @State private var km = Commute.defaultDistance
    @State private var month = Calendar.current.dateInterval(of: .month, for: Date())!.start
    @State private var selection: Set<Date> = []
    @State private var time = Date()
    @AppStorage("dailyKm") private var defaultKm = Commute.defaultDistance
    @State private var previous: [Commute]?
    @State private var applied: [Commute]?
    private var futureToday: Bool {
        let now = Date()
        return selection.contains(cal.startOfDay(for: now)) &&
            cal.component(.hour, from: time) * 60 + cal.component(.minute, from: time) >
            cal.component(.hour, from: now) * 60 + cal.component(.minute, from: now)
    }
    @State private var confirmDelete = false
    private let cal = Calendar.current
    private var days: [Date] {
        cal.range(of: .day, in: .month, for: month)!.compactMap {
            cal.date(byAdding: .day, value: $0 - 1, to: month)
        }
    }
    private var recorded: [Date: Double] {
        Dictionary(grouping: store.commutes, by: { cal.startOfDay(for: $0.date) })
            .mapValues { $0.reduce(0) { $0 + $1.km } }
    }
    private var monthKm: Double {
        store.commutes.filter { cal.isDate($0.date, equalTo: month, toGranularity: .month) }.reduce(0) { $0 + $1.km }
    }
    private var existing: Set<Date> { selection.intersection(recorded.keys) }
    private var fit: Set<String> { Set(store.rides.map(\.date)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(month.formatted(.dateTime.year().month(.wide)))
                    .font(.dashboardTitle)
                    .foregroundStyle(AppTheme.text)
                Button("上月", systemImage: "chevron.left") { shift(-1) }
                    .foregroundStyle(AppTheme.text)
                Button("下月", systemImage: "chevron.right") { shift(1) }
                    .foregroundStyle(AppTheme.text)
                    .disabled(cal.isDate(month, equalTo: Date(), toGranularity: .month))
                Spacer()
                if !cal.isDate(month, equalTo: Date(), toGranularity: .month) {
                    Button("回到本月") {
                        month = cal.dateInterval(of: .month, for: Date())!.start
                        selection = []
                    }
                }
                Text("本月通勤").font(.callout).foregroundStyle(AppTheme.textMuted)
                Text(monthKm.formatted() + " km").font(.title2.bold()).monospacedDigit().foregroundStyle(AppTheme.accentInk)
            }.labelStyle(.iconOnly)
            VStack(spacing: 14) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 6) {
                ForEach(Array("一二三四五六日"), id: \.self) { day in
                    Text(String(day))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(AppTheme.textMuted)
                }
                ForEach(0..<((cal.component(.weekday, from: month) + 5) % 7), id: \.self) { _ in Color.clear.frame(height: 1) }
                ForEach(days, id: \.self) { day in dayButton(day) }
            }
            HStack {
                Label("正式骑行", systemImage: "bicycle")
                Label("保养", systemImage: "wrench")
                Spacer()
                Button("选择未记录的工作日") {
                    selection = Set(days.filter { $0 <= Date() && !cal.isDateInWeekend($0) && recorded[$0] == nil })
                }
                Button("清除选择") { selection = [] }.disabled(selection.isEmpty)
            }
            .font(.caption)
            .foregroundStyle(AppTheme.textMuted)
            }.padding(16).cardStyle()
            HStack {
                Label("通勤记录", systemImage: "bicycle")
                    .font(.sectionTitle)
                    .foregroundStyle(AppTheme.text)
                Spacer()
                if !selection.isEmpty {
                    Text("已选 \(selection.count) 天 · " + (Double(selection.count) * km).formatted() + " km")
                        .font(.headline).foregroundStyle(AppTheme.accentInk)
                }
            }

            HStack {
                Text("每日距离").foregroundStyle(AppTheme.text)
                TextField("公里", value: $km, format: .number).frame(width: 65)
                Text("km").foregroundStyle(AppTheme.textMuted)
                Button("设为默认") { defaultKm = km }.disabled(km < 0.001 || !km.isFinite || defaultKm == km)
                DatePicker("用车时间", selection: $time, displayedComponents: .hourAndMinute)
                    .foregroundStyle(AppTheme.text)
                Spacer()
                Text("默认 " + defaultKm.formatted() + " km").foregroundStyle(AppTheme.textMuted)
            }
            if futureToday { Text("今日通勤时间不能晚于当前时间。").foregroundStyle(AppTheme.badInk) }
            if selection.contains(where: { fit.contains(Commute.day($0)) }) {
                Label("所选日期有 FIT 骑行，请确认没有重复计算。", systemImage: "exclamationmark.triangle").foregroundStyle(AppTheme.waitInk)
            }
            HStack {
                Text("每天一条，按所选时间计算保养里程。").font(.caption).foregroundStyle(AppTheme.textMuted)
                if let previous, applied == store.commutes {
                    Button("撤销上次操作") { if store.replaceCommutes(previous) { self.previous = nil } }
                }
                Spacer()
                if !existing.isEmpty {
                    Button("删除已选通勤", role: .destructive) { confirmDelete = true }
                }
                Button(existing.isEmpty ? "记录通勤" : "覆盖已选日期（已有 \(existing.count) 天）") { apply(delete: false) }
                    .buttonStyle(.borderedProminent).tint(AppTheme.action).controlSize(.large).disabled(selection.isEmpty || futureToday || km < 0.001 || !km.isFinite)
            }
        }
        .padding(24)
        .onAppear { km = defaultKm }
        .onChange(of: defaultKm) { old, new in if selection.isEmpty || km == old { km = new } }
        .onChange(of: selection) { _, selected in
            if selected.isEmpty { km = defaultKm; time = Date() }
        }
        .confirmationDialog("删除 \(existing.count) 天的通勤记录？", isPresented: $confirmDelete) {
            Button("删除", role: .destructive) { apply(delete: true) }
        }
    }

    private func dayButton(_ day: Date) -> some View {
        let active = selection.contains(day)
        let distance = recorded[day]
        let today = cal.isDateInToday(day)
        let hasFit = fit.contains(Commute.day(day))
        let hasMaintenance = store.history.contains { cal.isDate($0.date, inSameDayAs: day) }
        let isFuture = day > Date()
        let shape = RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
        let fill: Color = active
            ? AppTheme.primary.opacity(0.14)
            : distance != nil
                ? AppTheme.primary.opacity(0.08)
                : isFuture
                    ? AppTheme.cellMuted
                    : AppTheme.cellSubtle
        let strokeColor: Color = active
            ? AppTheme.primary
            : today
                ? AppTheme.primary.opacity(0.65)
                : .clear
        return Button {
            if active { selection.remove(day) }
            else {
                selection.insert(day)
                if selection.count == 1, let distance {
                    km = distance
                    time = store.commutes.first { cal.isDate($0.date, inSameDayAs: day) }?.date ?? Date()
                }
            }
        } label: {
            VStack(spacing: 4) {
                HStack(spacing: 3) {
                    Text(String(cal.component(.day, from: day)))
                        .font(.body.weight(today || active ? .semibold : .medium))
                        .monospacedDigit()
                        .foregroundStyle(today && !active ? AppTheme.accentInk : AppTheme.text)
                    if active {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(AppTheme.accentInk)
                    }
                    if hasFit {
                        Image(systemName: "bicycle")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(AppTheme.textMuted)
                    }
                    if hasMaintenance {
                        Image(systemName: "wrench")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(AppTheme.textMuted)
                    }
                }
                Text(distance.map { $0.formatted() + " km" } ?? (today ? "今天" : " "))
                    .font(.caption.weight(distance != nil ? .medium : .regular))
                    .monospacedDigit()
                    .foregroundStyle(distance != nil || today ? AppTheme.accentInk : .clear)
            }
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(fill, in: shape)
            .overlay(shape.stroke(strokeColor, lineWidth: active ? 1.5 : 1))
        }
        .buttonStyle(.plain)
        .disabled(isFuture)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func shift(_ delta: Int) {
        month = cal.date(byAdding: .month, value: delta, to: month)!
        selection = []
    }

    private func apply(delete: Bool) {
        let old = store.commutes
        var next = old.filter { !selection.contains(cal.startOfDay(for: $0.date)) }
        if !delete {
            for day in selection {
                let date = cal.date(bySettingHour: cal.component(.hour, from: time), minute: cal.component(.minute, from: time), second: 0, of: day)!
                next.append(Commute(date: min(date, Date()), km: km))
            }
        }
        if store.replaceCommutes(next.sorted { $0.date < $1.date }) {
            applied = store.commutes
            previous = old
            selection = []
        }
    }
}

struct BikeView: View {
    @Environment(DataStore.self) private var store
    var onRecord: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            let formalRatio = min(max(max(0, store.totalDistanceKm - store.commuteKm) / max(store.totalDistanceKm, 0.001), 0), 1)
            VStack(alignment: .leading, spacing: 14) {
                Label("车辆累计里程", systemImage: "bicycle")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(AppTheme.textMuted)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(store.totalDistanceKm, specifier: "%.1f")")
                        .font(.system(size: 42, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(AppTheme.text)
                    Text("km")
                        .font(.title3.weight(.medium))
                        .foregroundStyle(AppTheme.textMuted)
                }
                GeometryReader { proxy in
                    Capsule().fill(AppTheme.track)
                        .overlay(alignment: .leading) {
                            Capsule().fill(AppTheme.primary)
                                .frame(width: proxy.size.width * formalRatio)
                        }
                }
                .frame(height: 6)
                HStack {
                    Label {
                        Text("正式骑行 \(store.totalDistanceKm - store.commuteKm, specifier: "%.1f") km")
                            .foregroundStyle(AppTheme.text)
                    } icon: {
                        Image(systemName: "figure.outdoor.cycle")
                            .foregroundStyle(AppTheme.accentInk)
                    }
                    Spacer()
                    Label {
                        Text("日常通勤 \(store.commuteKm, specifier: "%.1f") km")
                            .foregroundStyle(AppTheme.textMuted)
                    } icon: {
                        Image(systemName: "bicycle")
                            .foregroundStyle(AppTheme.textMuted)
                    }
                }
                .font(.callout.weight(.medium))
                .monospacedDigit()
            }
            .padding(22)
            .cardStyle()
            MaintenanceSection()
            Divider()
            HStack {
                Text("保养历史")
                    .font(.title2.bold())
                    .foregroundStyle(AppTheme.text)
                Spacer()
                Button("记录保养", systemImage: "plus", action: onRecord)
            }
            if store.history.isEmpty { Text("尚未记录保养").foregroundStyle(AppTheme.textMuted) }
            ForEach(store.history.sorted { $0.date > $1.date }) { entry in
                HStack {
                    Text(entry.date.formatted(date: .abbreviated, time: .shortened)).foregroundStyle(AppTheme.textMuted)
                    Text(entry.title).foregroundStyle(AppTheme.text)
                    Spacer()
                    Text("\(store.rideTotals(at: entry.date).distanceKm, specifier: "%.1f") km")
                        .monospacedDigit()
                        .foregroundStyle(AppTheme.text)
                }
            }
        }.padding(24)
    }
}
