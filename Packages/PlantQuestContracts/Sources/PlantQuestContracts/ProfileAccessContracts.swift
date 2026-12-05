public protocol StudentPublicProfileAccessAuthorizing: Sendable {
    /// Returns normally only when the viewer may read the subject's public profile.
    func authorize(_ query: StudentPublicProfileQuery) async throws
}
