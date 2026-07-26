//
//  myDayApp.swift
//  myDay
//
//  Created by Shresth Jain on 03/02/26.
//

import SwiftUI
import SwiftData

@main
struct myDayApp: App {
    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            TimeEntry.self,
        ])
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

        do {
            return try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            ContentView(context: sharedModelContainer.mainContext)
                .tint(.primary)
        }
        .modelContainer(sharedModelContainer)
    }
}
