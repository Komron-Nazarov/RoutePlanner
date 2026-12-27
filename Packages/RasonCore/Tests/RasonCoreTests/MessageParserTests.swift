//
//  MessageParserTests.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import RasonCore
import Testing

@Suite struct MessageParserTests {
    @Test func findsPhoneAndSum() {
        let result = MessageParser.parse("Салом! Беру серую сумку за 260 сомони. Тел 00 000 12 12, дом за рынком")
        #expect(result.phones == ["+992 00 000 12 12"])
        #expect(result.amounts == [Money(somoni: 260)])
    }

    @Test(arguments: ["+992000001212", "992 00 000-12-12", "+992 (00) 000 12 12", "000001212"])
    func readsPhoneFormats(text: String) {
        #expect(MessageParser.parse(text).phones == ["+992 00 000 12 12"])
    }

    @Test(arguments: ["95,50 смн", "95.5 TJS", "95,50с.", "95.50 somoni"])
    func readsCurrencies(text: String) {
        #expect(MessageParser.parse(text).amounts == [Money(dirams: 9_550)])
    }

    @Test func offersBothReadingsOfASplitNumber() {
        #expect(MessageParser.parse("1 260 сомони").amounts == [Money(somoni: 1_260), Money(somoni: 260)])
        #expect(MessageParser.parse("размер 38 260 сомони").amounts.first == Money(somoni: 260))
    }

    @Test func keepsSeveralSums() {
        let result = MessageParser.parse("Сумка 180 сом, доставка 20 сом")
        #expect(result.amounts == [Money(somoni: 180), Money(somoni: 20)])
    }

    @Test func sumNextToAPhone() {
        let result = MessageParser.parse("260 000001212")
        #expect(result.phones == ["+992 00 000 12 12"])
        #expect(result.amounts.isEmpty)
        #expect(MessageParser.parse("Цена: 260, 000001212").amounts == [Money(somoni: 260)])
    }

    @Test func nothingToFind() {
        let result = MessageParser.parse("Есть красная? Размер 38")
        #expect(result.phones.isEmpty)
        #expect(result.amounts.isEmpty)
    }
}
