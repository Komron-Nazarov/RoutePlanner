//
//  ReceivingTests.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import RasonCore
import Testing

@Suite struct ReceivingTests {
    @Test func onlyIntactGoodsAreReady() {
        #expect(Availability.allCases.filter(\.isReady) == [.atDepot, .onHand])
        #expect(ReceiptMark.arrived.availability.isReady)
        #expect(!ReceiptMark.damaged.availability.isReady)
        #expect(!ReceiptMark.missing.availability.isReady)
    }

    @Test func routeNeedsAPointAndAnOpenOrder() {
        #expect(Readiness.canGoOnRoute(.onHand, .waiting, hasPoint: true))
        #expect(!Readiness.canGoOnRoute(.onHand, .waiting, hasPoint: false))
        #expect(!Readiness.canGoOnRoute(.onHand, .delivered, hasPoint: true))
        #expect(!Readiness.canGoOnRoute(.damaged, .waiting, hasPoint: true))
    }

    @Test func marksSurviveTheRoundTrip() {
        for mark in ReceiptMark.allCases { #expect(ReceiptMark(mark.availability) == mark) }
        #expect(ReceiptMark(.inTransit) == nil)
    }
}
