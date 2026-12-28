//
//  DayTotal.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

public enum PaymentMethod: String, Codable, CaseIterable, Sendable {
    case cash, transfer
}

public enum EntryKind: String, Codable, Sendable {
    case payment, refund, cargoFee
}

public struct CashEntry: Hashable, Sendable {
    public let kind: EntryKind
    public let method: PaymentMethod
    public let amount: Money

    public init(_ kind: EntryKind, _ method: PaymentMethod, _ amount: Money) {
        self.kind = kind
        self.method = method
        self.amount = amount
    }
}

/// What should be in the wallet at the end of the day and what was counted by hand.
public struct DayTotal: Equatable, Sendable {
    public let float: Money
    public let cash: Money
    public let transfers: Money
    public let cargoCash: Money
    public let refundsCash: Money
    public let counted: Money?

    public init(float: Money, entries: [CashEntry], counted: Money? = nil) {
        func sum(_ kind: EntryKind, _ method: PaymentMethod) -> Money {
            entries.filter { $0.kind == kind && $0.method == method }.map(\.amount).total()
        }
        self.float = float
        self.counted = counted
        cash = sum(.payment, .cash)
        transfers = sum(.payment, .transfer) - sum(.refund, .transfer)
        cargoCash = sum(.cargoFee, .cash)
        refundsCash = sum(.refund, .cash)
    }

    /// A wallet cannot hold less than nothing: what it lacked was paid from the owner's own money.
    public var expected: Money { max(balance, .zero) }
    public var ownMoney: Money { max(-balance, .zero) }
    public var difference: Money? { counted.map { $0 - expected } }

    private var balance: Money { float + cash - cargoCash - refundsCash }
}
