extension Optional {
  /// Whether there’s something to present. Setting `false` puts it away.
  var isPresented: Bool {
    get { self != nil }
    set { if !newValue { self = nil } }
  }
}

extension Equatable {
  /// Whether this is `value`, for a menu item with a checkmark. Choosing the item makes it so.
  subscript(is value: Self) -> Bool {
    get { self == value }
    set { if newValue { self = value } }
  }
}
