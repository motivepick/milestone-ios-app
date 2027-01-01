import Testing
@testable import Milestone

/// The cases of fractional-indexing, so the keys are the same as the back end makes
struct OrderKeysTests {
    @Test(arguments: [
        (nil, nil, "a0"),
        (nil, "a0", "Zz"),
        (nil, "Zz", "Zy"),
        ("a0", nil, "a1"),
        ("a1", nil, "a2"),
        ("a0", "a1", "a0V"),
        ("a1", "a2", "a1V"),
        ("a0V", "a1", "a0l"),
        ("Zz", "a0", "ZzV"),
        ("Zz", "a1", "a0"),
        (nil, "Y00", "Xzzz"),
        ("bzz", nil, "c000"),
        ("a0", "a0V", "a0G"),
        ("a0", "a0G", "a08"),
        ("b125", "b129", "b127"),
        ("a0", "a1V", "a1"),
        ("Zz", "a01", "a0"),
        (nil, "a0V", "a0"),
        (nil, "b999", "b99"),
        (nil, "A00000000000000000000000000", "invalid order key: A00000000000000000000000000"),
        (nil, "A000000000000000000000000001", "A000000000000000000000000000V"),
        ("zzzzzzzzzzzzzzzzzzzzzzzzzzy", nil, "zzzzzzzzzzzzzzzzzzzzzzzzzzz"),
        ("zzzzzzzzzzzzzzzzzzzzzzzzzzz", nil, "zzzzzzzzzzzzzzzzzzzzzzzzzzzV"),
        ("a00", nil, "invalid order key: a00"),
        ("a00", "a1", "invalid order key: a00"),
        ("0", "1", "invalid order key head: 0"),
        ("a1", "a0", "a1 >= a0"),
    ] as [(String?, String?, String)])
    func theKeysAreTheSameAsFractionalIndexingMakes(a: String?, b: String?, expected: String) {
        let actual: String
        do { actual = try OrderKeys.between(a, b) } catch { actual = error.description }
        #expect(actual == expected)
    }

    @Test func manyKeysAreInOrder() throws {
        #expect(try OrderKeys.between(nil, nil, count: 3) == ["a0", "a1", "a2"])
        #expect(try OrderKeys.between(nil, "a0", count: 2) == ["Zy", "Zz"])
        let keys = try OrderKeys.between("a0", "a1", count: 20)
        #expect(keys == keys.sorted(by: OrderKeys.less))
        #expect(Set(keys).count == 20)
    }
}
