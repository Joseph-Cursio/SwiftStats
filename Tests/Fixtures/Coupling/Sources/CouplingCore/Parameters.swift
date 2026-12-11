/// Parameters of each kind, each count its own: defaulted 1, variadic 2,
/// `inout` 3, closure 5 of which escaping 4 (three `@escaping` and one
/// optional).
struct Parameters {
    /// Takes every kind of parameter.
    func configure(
        limit: Int = 1,
        _ first: Int...,
        second: Int...,
        total: inout Int,
        count: inout Int,
        flag: inout Bool,
        run: () -> Void,
        store: @escaping () -> Void,
        keep: @escaping (Int) -> Int,
        save: @escaping () -> Void,
        later: (() -> Void)?
    ) {
        total += limit + first.count + second.count
        count += 1
        flag.toggle()
        run()
        later?()
    }
}
