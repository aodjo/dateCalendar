// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

struct Card: View {
    @ObservedObject var model: Interaction
    var month: Month { model.month }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 4) {
                Text(month.title).font(.system(size: 19, weight: .bold))
                Spacer()
                action("이전 달", "chevron.left", .previous)
                Button("오늘") { model.month = Month(.now) }
                    .font(.system(size: 12, weight: .semibold))
                    .buttonStyle(.plain).padding(.horizontal, 9).frame(height: 25)
                    .background(.primary.opacity(0.09), in: Capsule())
                    .record(.today, model)
                action("다음 달", "chevron.right", .next)
                action("설정", "gearshape", .settings)
                action("달력 접기", "chevron.up", .collapse)
            }
            Divider()
            Grid(horizontalSpacing: 0, verticalSpacing: 3) {
                GridRow {
                    ForEach(0..<7, id: \.self) { index in
                        Text(["일","월","화","수","목","금","토"][index])
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(color(index).opacity(0.78))
                            .frame(width: 44, height: 20)
                    }
                }
                ForEach(0..<6, id: \.self) { row in
                    GridRow {
                        ForEach(0..<7, id: \.self) { col in
                            day(month.days[row * 7 + col], col)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 18)
        .frame(width: Center.cardWidth, height: 300)
        .coordinateSpace(name: "card")
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            model.month = Month(.now)
        }
    }

    func action(_ title: String, _ icon: String, _ control: Control) -> some View {
        Button(action: { model.perform(control) }) {
            Image(systemName: icon).font(.system(size: 13, weight: .semibold))
                .frame(width: 26, height: 28).contentShape(Rectangle())
        }.buttonStyle(.plain).record(control, model).help(title).accessibilityLabel(title)
    }

    func color(_ index: Int) -> Color {
        index == 0 ? .red : index == 6 ? .blue : .primary
    }

    func day(_ date: Date?, _ col: Int) -> some View {
        let today = date.map { month.calendar.isDateInToday($0) } ?? false
        return Text(date.map { String(month.calendar.component(.day, from: $0)) } ?? "")
            .font(.system(size: 15, weight: today ? .bold : .medium, design: .rounded))
            .foregroundStyle(today ? .white : color(col))
            .frame(width: 44, height: 31)
            .background { if today { Circle().fill(.red) } }
    }
}

private extension View {
    func record(_ control: Control, _ model: Interaction) -> some View {
        onGeometryChange(for: CGRect.self) { $0.frame(in: .named("card")) } action: {
            model.buttons[control] = $0
        }
    }
}
