import SwiftUI
import WidgetKit

@main
struct MilestoneWidgetBundle: WidgetBundle {
    var body: some Widget {
        TasksWidget()
        NewTaskWidget()
    }
}
