struct DisplaySelection {
    enum Event {
        case selected
        case finish
        case unchanged
    }

    private(set) var screenID: UInt32?
    private(set) var ended = false
    let builtIn: Set<UInt32>

    mutating func receive(_ active: [UInt32]?) -> Event {
        guard !ended else { return .unchanged }
        guard let active else {
            ended = true
            return .finish
        }
        guard active.count == 1, let id = active.first, builtIn.contains(id) else { return .unchanged }
        guard let screenID else {
            self.screenID = id
            return .selected
        }
        guard id != screenID else { return .unchanged }
        ended = true
        return .finish
    }
}
