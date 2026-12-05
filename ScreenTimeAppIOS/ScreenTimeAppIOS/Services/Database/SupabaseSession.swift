import Foundation
import Supabase

struct SupabaseSession {
    let client: SupabaseClient

    init(client: SupabaseClient = SupabaseClientProvider.shared) {
        self.client = client
    }

    func currentUserID() async throws -> UUID {
        try await client.auth.session.user.id
    }

    func resolvedUserID(_ userID: UUID?) async throws -> UUID {
        if let userID {
            return userID
        }
        return try await currentUserID()
    }
}
