import Foundation
import PlantQuestContracts

/// In-memory contract mock used by package tests and composition prototypes.
public actor InMemoryBadgeEventPublisher: DomainEventPublishing {
    private var events: [BadgeUnlocked] = []
    private var failuresRemaining: Int

    public init(failuresRemaining: Int = 0) {
        precondition(failuresRemaining >= 0)
        self.failuresRemaining = failuresRemaining
    }

    public func publish<Event: DomainEvent>(_ event: Event) async throws {
        if failuresRemaining > 0 {
            failuresRemaining -= 1
            throw ContractFailure(
                code: .unavailable,
                diagnostic: "Injected badge publisher failure.",
                isRetryable: true
            )
        }

        if let badgeUnlocked = event as? BadgeUnlocked {
            events.append(badgeUnlocked)
        }
    }

    public func publishedBadgeUnlockedEvents() -> [BadgeUnlocked] {
        events
    }
}
