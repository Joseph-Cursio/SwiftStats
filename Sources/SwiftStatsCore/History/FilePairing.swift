//
//  FilePairing.swift
//  SwiftStatsCore
//
//  Matches families that several files could each claim, file by file (PRD
//  §7.13): those with one key (issue 114), and those whose keys differ only
//  in their file parts, as private functions of one name do. `diff`'s rules
//  leave both unmatched, since a key several families hold is no evidence of
//  which is which; which file each file became is.
//

/// Matches families by their files.
enum FilePairing {
    /// The matches, and the families left on each side.
    struct Result {
        /// The matched families.
        let matches: [FamilyMatcher.Match]
        /// Old families with no match.
        let unmatchedOld: [FunctionFamily]
        /// New families with no match.
        let unmatchedNew: [FunctionFamily]
    }

    /// The matches between `old` and `new` families of one key, then, of
    /// those `diff`'s first rule wouldn't match by key, of one key apart
    /// from the file part. `newFile` gives the file an old file became, and
    /// `originalIDs` the ids of old families from before their file's move
    /// to another target: families alike only since that move aren't
    /// matched here.
    static func match(
        _ old: [FunctionFamily],
        _ new: [FunctionFamily],
        originalIDs: [FamilyRef: String],
        newFile: (String) -> String?
    ) -> Result {
        let sameKey = pair(old, new, originalIDs: originalIDs, newFile: newFile) { id, _ in id }
        let (oldLeft, newLeft) = (sameKey.unmatchedOld, sameKey.unmatchedNew)
        let settled = idsHeldOnce(oldLeft).intersection(idsHeldOnce(newLeft))
        let sameForm = pair(
            oldLeft.filter { settled.contains($0.id) == false },
            newLeft.filter { settled.contains($0.id) == false },
            originalIDs: originalIDs,
            newFile: newFile,
            form: KeyForm.withoutFile(_:file:)
        )
        return Result(
            matches: sameKey.pairs.map { FamilyMatcher.Match(old: $0.0, new: $0.1, method: .key) }
                + sameForm.pairs.map { FamilyMatcher.Match(old: $0.0, new: $0.1, method: .fileScopedKey) },
            unmatchedOld: oldLeft.filter { settled.contains($0.id) } + sameForm.unmatchedOld,
            unmatchedNew: newLeft.filter { settled.contains($0.id) } + sameForm.unmatchedNew
        )
    }

    /// The ids exactly one of `families` holds.
    private static func idsHeldOnce(_ families: [FunctionFamily]) -> Set<String> {
        Set(Dictionary(grouping: families, by: \.id).filter { $0.value.count == 1 }.keys)
    }

    /// Pairs the families whose `form`, of an id and its file, several hold
    /// on either side, each with the one of the same form in the file its
    /// own became, when each is the only one of its file.
    private static func pair(
        _ old: [FunctionFamily],
        _ new: [FunctionFamily],
        originalIDs: [FamilyRef: String],
        newFile: (String) -> String?,
        form: (_ id: String, _ file: String) -> String
    ) -> Pairing<FunctionFamily> {
        let oldForms = old.map { FamilyRef(id: form($0.id, $0.file), file: $0.file) }
        let newForms = new.map { FamilyRef(id: form($0.id, $0.file), file: $0.file) }
        let originalForms = old.map { family in
            form(originalIDs[FamilyRef(family)] ?? family.id, family.file)
        }
        let sharedOld = Dictionary(grouping: old.indices) { originalForms[$0] }.values
            .filter { $0.count > 1 }.flatMap { group in group.map { oldForms[$0].id } }
        let sharedNew = Dictionary(grouping: newForms, by: \.id).filter { $0.value.count > 1 }.keys
        let shared = Set(sharedOld).union(sharedNew)
        guard shared.isEmpty == false else {
            return Pairing(pairs: [], unmatchedOld: old, unmatchedNew: new)
        }
        let oldCounts = Dictionary(oldForms.map { ($0, 1) }, uniquingKeysWith: +)
        let newByForm = Dictionary(grouping: new.indices) { newForms[$0] }
        var result = Pairing<FunctionFamily>(pairs: [], unmatchedOld: [], unmatchedNew: [])
        var paired: Set<Int> = []
        for (family, ref) in zip(old, oldForms) {
            if shared.contains(ref.id), oldCounts[ref] == 1, let file = newFile(ref.file),
               let others = newByForm[FamilyRef(id: ref.id, file: file)], others.count == 1 {
                result.pairs.append((family, new[others[0]]))
                paired.insert(others[0])
            } else {
                result.unmatchedOld.append(family)
            }
        }
        result.unmatchedNew = new.indices.filter { paired.contains($0) == false }.map { new[$0] }
        return result
    }
}
