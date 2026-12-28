//
//  MoneyTests.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import RasonCore
import Testing

@Suite struct MoneyTests {
    @Test(arguments: [("180", 18_000), ("1 250", 125_000), ("95,5", 9_550), ("95.05", 9_505), ("7,", 700)])
    func readsTypedSums(text: String, dirams: Int) {
        #expect(Money(text: text)?.dirams == dirams)
    }

    @Test(arguments: ["", "abc", "1.2.3", "-5", "12,345", "9999999999"])
    func rejectsWrongSums(text: String) {
        #expect(Money(text: text) == nil)
    }

    @Test func formatsThousandsAndDirams() {
        #expect(Money(somoni: 1_234_567).text == "1\u{00A0}234\u{00A0}567")
        #expect(Money(dirams: 9_505).text == "95,05")
        #expect(Money(somoni: -20).signedText == "−20")
        #expect(Money(somoni: 20).signedText == "+20")
        #expect(Money.zero.signedText == "0")
    }

    @Test func countsTheDay() {
        let total = DayTotal(
            float: Money(somoni: 500),
            entries: [
                CashEntry(.payment, .cash, Money(somoni: 1_840)),
                CashEntry(.payment, .transfer, Money(somoni: 900)),
                CashEntry(.cargoFee, .cash, Money(somoni: 320)),
                CashEntry(.refund, .cash, Money(somoni: 150)),
                CashEntry(.refund, .transfer, Money(somoni: 100))
            ],
            counted: Money(somoni: 1_850)
        )
        #expect(total.expected == Money(somoni: 1_870))
        #expect(total.difference == Money(somoni: -20))
        #expect(total.transfers == Money(somoni: 800))
        #expect(total.ownMoney == .zero)
    }

    @Test func refundWithoutCashIsPaidFromOwnMoney() {
        let total = DayTotal(float: .zero, entries: [CashEntry(.refund, .cash, Money(somoni: 180))], counted: .zero)
        #expect(total.expected == .zero)
        #expect(total.ownMoney == Money(somoni: 180))
        #expect(total.difference == .zero)
    }

    @Test func feeAboveTheCashIsPaidFromOwnMoney() {
        let entries = [CashEntry(.payment, .cash, Money(somoni: 50)), CashEntry(.cargoFee, .cash, Money(somoni: 340))]
        let total = DayTotal(float: Money(somoni: 100), entries: entries, counted: Money(somoni: 20))
        #expect(total.expected == .zero)
        #expect(total.ownMoney == Money(somoni: 190))
        #expect(total.difference == Money(somoni: 20))
    }

    @Test func cargoPaidByTransferLeavesCashAlone() {
        let total = DayTotal(float: Money(somoni: 100), entries: [CashEntry(.cargoFee, .transfer, Money(somoni: 340))])
        #expect(total.expected == Money(somoni: 100))
        #expect(total.difference == nil)
    }
}
