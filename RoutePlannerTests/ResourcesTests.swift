//
//  ResourcesTests.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import Foundation
import RasonCore
import Testing
@testable import RoutePlanner

struct ResourcesTests {
    @Test(arguments: LegalDocument.allCases)
    func legalTextIsInTheApp(document: LegalDocument) {
        #expect(document.text.count > 500)
    }

    @Test(arguments: ["0-255", "256-511", "1024-1279", "8192-8447"])
    func glyphsAreInTheApp(range: String) {
        #expect(Bundle.main.url(forResource: range, withExtension: "pbf") != nil)
    }

    @Test func linkSchemeIsTheSameInTheAppAndInTheCode() throws {
        let types = try #require(Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]])
        #expect(types.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] } == [TrackingLink.scheme])
    }

    @Test func roadsAroundTheShopAreConnected() async throws {
        let legs = await RoadStore.shared.legs([DemoData.shop, DemoData.depot, DemoData.shop])
        #expect(legs.count == 2)
        for leg in legs {
            #expect(leg.points.count > 10)
            #expect(leg.length >= DemoData.shop.distance(to: DemoData.depot) * 0.9)
        }
    }
}
