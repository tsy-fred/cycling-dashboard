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
                Text(month.formatted(.dateTime.year().month(.wide))).font(.dashboardTitle)
                Button("上月", systemImage: "chevron.left") { shift(-1) }
                Button("下月", systemImage: "chevron.right") { shift(1) }
                    .disabled(cal.isDate(month, equalTo: Date(), toGranularity: .month))
                Spacer()
                if !cal.isDate(month, equalTo: Date(), toGranularity: .month) {
                    Button("回到本月") {
                        month = cal.dateInterval(of: .month, for: Date())!.start
                        selection = []
                    }
                }
                Text("本月通勤").font(.callout).foregroundStyle(.secondary)
                Text(monthKm.formatted() + " km").font(.title2.bold()).monospacedDigit().foregroundStyle(AppTheme.accentInk)
            }.labelStyle(.iconOnly)
            VStack(spacing: 14) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 6) {
                ForEach(Array("一二三四五六日"), id: \.self) { day in Text(String(day)).foregroundStyle(.secondary) }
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
            }.font(.callout)
            }.padding(16).cardStyle()
            HStack {
                Label("通勤记录", systemImage: "bicycle").font(.sectionTitle)
                Spacer()
                if !selection.isEmpty {
                    Text("已选 \(selection.count) 天 · " + (Double(selection.count) * km).formatted() + " km")
                        .font(.headline).foregroundStyle(AppTheme.accentInk)
                }
            }

            HStack {
                Text("每日距离")
                TextField("公里", value: $km, format: .number).frame(width: 65)
                Text("km")
                Button("设为默认") { defaultKm = km }.disabled(km < 0.001 || !km.isFinite || defaultKm == km)
                DatePicker("用车时间", selection: $time, displayedComponents: .hourAndMinute)
                Spacer()
                Text("默认 " + defaultKm.formatted() + " km").foregroundStyle(.secondary)
            }
            if futureToday { Text("今日通勤时间不能晚于当前时间。").foregroundStyle(.red) }
            if selection.contains(where: { fit.contains(Commute.day($0)) }) {
                Label("所选日期有 FIT 骑行，请确认没有重复计算。", systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
            }
            HStack {
                Text("每天一条，按所选时间计算保养里程。").font(.caption).foregroundStyle(.secondary)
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
                HStack(spacing: 4) {
                    Text(String(cal.component(.day, from: day))).font(.body.weight(.semibold))
                        .foregroundStyle(today && !active ? AppTheme.accentInk : Color.primary)
                    if active { Image(systemName: "checkmark.circle.fill").font(.caption) }
                    if fit.contains(Commute.day(day)) { Image(systemName: "bicycle") }
                    if store.history.contains(where: { cal.isDate($0.date, inSameDayAs: day) }) { Image(systemName: "wrench") }
                }
                Text(distance.map { $0.formatted() + " km" } ?? (today ? "今天" : " ")).font(.caption.weight(.medium)).foregroundStyle(AppTheme.accentInk)
            }
            .frame(maxWidth: .infinity, minHeight: 55)
            .background(active ? AppTheme.primary.opacity(0.24) : distance != nil ? AppTheme.accentWash : AppTheme.surfaceHover, in: .rect(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(active || today ? AppTheme.primary : .clear, lineWidth: active ? 2 : 1))
        }.buttonStyle(.plain).disabled(day > Date()).accessibilityAddTraits(active ? .isSelected : [])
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
            VStack(alignment: .leading, spacing: 15) {
                Label("车辆累计里程", systemImage: "bicycle").font(.headline).foregroundStyle(AppTheme.accentInk)
                Text("\(store.totalDistanceKm, specifier: "%.1f") km")
                    .font(.system(size: 42, weight: .semibold, design: .rounded)).monospacedDigit()
                GeometryReader { proxy in
                    Capsule().fill(AppTheme.primary.opacity(0.22))
                        .overlay(alignment: .leading) {
                            Capsule().fill(AppTheme.primary.gradient)
                                .frame(width: proxy.size.width * max(0, store.totalDistanceKm - store.commuteKm) / max(store.totalDistanceKm, 0.001))
                        }
                }.frame(height: 7)
                HStack {
                    Label("正式骑行 \(store.totalDistanceKm - store.commuteKm, specifier: "%.1f") km", systemImage: "figure.outdoor.cycle")
                    Spacer()
                    Label("日常通勤 \(store.commuteKm, specifier: "%.1f") km", systemImage: "bicycle")
                }.font(.callout.weight(.medium))
            }
            .padding(22)
            .background(LinearGradient(colors: [AppTheme.accentWash, .clear], startPoint: .topLeading, endPoint: .bottomTrailing)).cardStyle()
            MaintenanceSection()
            Divider()
            HStack {
                Text("保养历史").font(.title2.bold())
                Spacer()
                Button("记录保养", systemImage: "plus", action: onRecord)
            }
            if store.history.isEmpty { Text("尚未记录保养").foregroundStyle(.secondary) }
            ForEach(store.history.sorted { $0.date > $1.date }) { entry in
                HStack {
                    Text(entry.date.formatted(date: .abbreviated, time: .shortened)).foregroundStyle(.secondary)
                    Text(entry.title)
                    Spacer()
                    Text("\(store.rideTotals(at: entry.date).distanceKm, specifier: "%.1f") km").monospacedDigit()
                }
            }
        }.padding(24)
    }
}
