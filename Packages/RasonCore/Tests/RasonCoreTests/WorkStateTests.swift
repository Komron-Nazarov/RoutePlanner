//
//  WorkStateTests.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 28/12/26.
//

import Testing
@testable import RasonCore

struct WorkStateTests {
    @Test func newShopGoesFromThePointToTheFirstRoute() {
        var state = WorkState(hasShop: false)
        #expect(state.next == .setShop)
        state.hasShop = true
        #expect(state.next == .addOrder)
        state.withoutPoint = 1
        #expect(state.next == .addPoint)
        (state.withoutPoint, state.ready) = (0, 1)
        #expect(state.next == .buildRoute)
        state.route = .draft
        #expect(state.next == .start)
        state.route = .driving
        #expect(state.next == .drive)
        state.route = .lastStop
        #expect(state.next == .countCash)
    }

    @Test func arrivedBatchComesBeforeTheRoute() {
        #expect(WorkState(hasShop: true, toReceive: 1, ready: 3).next == .receive)
    }

    @Test func routeOnTheRoadIsNotInterrupted() {
        #expect(WorkState(hasShop: false, route: .driving, toReceive: 2, ready: 1).next == .drive)
    }

    @Test func openCashIsCountedWhenNothingIsLeftToDeliver() {
        #expect(WorkState(hasShop: true, ready: 1, hasOpenCash: true).next == .buildRoute)
        #expect(WorkState(hasShop: true, inTransit: 4, hasOpenCash: true).next == .countCash)
        #expect(WorkState(hasShop: true, inTransit: 4).next == .waitForBatch)
    }

    @Test func stepsGoForward() {
        let day: [NextAction] = [.addOrder, .buildRoute, .drive, .countCash]
        #expect(day.map(\.step) == WorkStep.allCases)
    }
}
