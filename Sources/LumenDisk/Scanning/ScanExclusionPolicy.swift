enum ScanExclusionPolicy {
    static func shouldOmitDirectory(named name: String) -> Bool {
        name == ".nofollow"
    }
}
