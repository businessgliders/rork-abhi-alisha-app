import Foundation
import Network
import Observation
import Supabase
import SwiftUI
import UIKit

/// The Wedding Week photographs: read by every guest with no sign-in, added and managed
/// only by the couple.
///
/// The list is kept on the phone so the timeline opens instantly and offline, and
/// thumbnails go through `ImageCache`, so anything seen once stays available. New
/// photographs arrive live. Uploads are a queue saved to disk: each photo gets three
/// attempts with a time limit each, a photo that spends all three is set aside with a
/// visible failed state (retry or remove) while the rest of the batch carries on,
/// nothing moves while offline, and whatever is left when the app closes carries on
/// next time it opens — failed photos included, until they are retried or removed.
@Observable
final class WeddingPhotoStore {
    static let shared = WeddingPhotoStore()

    private(set) var photos: [WeddingPhoto] = []
    private(set) var hasLoaded = false
    private(set) var queue: [WeddingUploadJob] = []
    /// How many photos this upload run started with, for "12 of 23".
    private(set) var runTotal = 0
    private(set) var isOnline = true
    private(set) var busyIDs: Set<String> = []
    var notice: String?

    /// Photos this person has reported: hidden on this phone only, straight away,
    /// until the couple looks at the report. Kept in plain defaults, not the wedding disk.
    private static let hiddenKey = "weddingWeek.hiddenPhotoIDs"
    private(set) var hiddenPhotoIDs: Set<String>

    /// One attempt's ceiling, so a stalled request can never hold the percentage still.
    static let attemptTimeout: Duration = .seconds(90)

    private var channel: RealtimeChannelV2?
    private var listenTasks: [Task<Void, Never>] = []
    private var isUploading = false
    private var monitor: NWPathMonitor?
    private var backgroundTask: UIBackgroundTaskIdentifier = .invalid

    private var client: SupabaseClient { ChatBackend.client }

    private init() {
        hiddenPhotoIDs = Set(UserDefaults.standard.stringArray(forKey: Self.hiddenKey) ?? [])
        photos = WeddingPhotoDisk.loadPhotos() ?? []
        queue = WeddingPhotoDisk.loadQueue() ?? []
        runTotal = queue.count
        hasLoaded = !photos.isEmpty
    }

    // MARK: - Reading

    func photos(for eventID: String) -> [WeddingPhoto] {
        let all = photos.filter { $0.eventID == eventID && !hiddenPhotoIDs.contains($0.id) }
            .sorted { $0.sortDate < $1.sortDate }
        guard let cover = all.first(where: \.isCover) else { return all }
        return [cover] + all.filter { $0.id != cover.id }
    }

    var isUploadingAnything: Bool { hasActiveJobs }
    /// Photos still being sent, or waiting to be — failed ones are not among them.
    var activeJobs: [WeddingUploadJob] { queue.filter { !$0.isFailed } }
    /// Photos that spent every attempt and now wait for Retry or Remove.
    var failedJobs: [WeddingUploadJob] { queue.filter(\.isFailed) }
    var hasActiveJobs: Bool { queue.contains { !$0.isFailed } }
    /// True while anything should stay on screen: sending, waiting, or failed.
    var hasPendingWork: Bool { !queue.isEmpty }
    var uploadedInRun: Int { max(runTotal - queue.count, 0) }

    /// Hides a photo on this phone the moment it's reported. The disk copy stays,
    /// so an undo would be instant — but nothing reported is shown again anywhere.
    func hideLocally(_ id: String) {
        withAnimation(.calm) { _ = hiddenPhotoIDs.insert(id) }
        UserDefaults.standard.set(Array(hiddenPhotoIDs), forKey: Self.hiddenKey)
    }

    // MARK: - Refresh and live updates

    /// Another wedding opened: show its photos from the phone, then read them fresh.
    func switchWedding() {
        stopListening()
        photos = WeddingPhotoDisk.loadPhotos() ?? []
        hasLoaded = !photos.isEmpty
        Task { await refresh() }
    }

    private func stopListening() {
        listenTasks.forEach { $0.cancel() }
        listenTasks = []
        if let channel {
            self.channel = nil
            Task { await ChatBackend.client.removeChannel(channel) }
        }
    }

    func refresh() async {
#if DEBUG && targetEnvironment(simulator)
        if ScreenshotFixture.suspendNetwork { return }
#endif
        let weddingID = ActiveWedding.id.lowercased()
        do {
            let rows: [WeddingPhoto] = try await client
                .from("event_photos")
                .select(WeddingPhoto.columns)
                .eq("wedding_id", value: weddingID)
                .order("taken_at", ascending: true)
                .execute()
                .value
            guard weddingID == ActiveWedding.id.lowercased() else { return }
            withAnimation(.calm) {
                photos = rows
                hasLoaded = true
            }
            persist()
            ImageCache.shared.prefetch(rows.compactMap(\.thumbURL))
        } catch {
            hasLoaded = true
            print("[WeddingWeek] refresh postponed")
        }
        startListening()
    }

    private func startListening() {
        guard channel == nil else { return }
        let weddingID = ActiveWedding.id.lowercased()
        let channel = client.channel("event-photos-\(weddingID)")
        let filter = RealtimePostgresFilter.eq("wedding_id", value: weddingID)
        let inserts = channel.postgresChange(InsertAction.self, schema: "public", table: "event_photos", filter: filter)
        let updates = channel.postgresChange(UpdateAction.self, schema: "public", table: "event_photos", filter: filter)
        let deletes = channel.postgresChange(DeleteAction.self, schema: "public", table: "event_photos")
        self.channel = channel
        listenTasks = [
            Task {
                for await change in inserts {
                    if let photo = try? change.decodeRecord(as: WeddingPhoto.self, decoder: ChatJSON.decoder) {
                        WeddingPhotoStore.shared.ingest(photo)
                    }
                }
            },
            Task {
                for await change in updates {
                    if let photo = try? change.decodeRecord(as: WeddingPhoto.self, decoder: ChatJSON.decoder) {
                        WeddingPhotoStore.shared.ingest(photo)
                    }
                }
            },
            Task {
                for await change in deletes {
                    if let id = change.oldRecord["id"].flatMap(Self.idString) {
                        WeddingPhotoStore.shared.forget(id)
                    } else {
                        // Without the old row there is no telling which one went; read again.
                        await WeddingPhotoStore.shared.refresh()
                    }
                }
            }
        ]
        Task {
            do { try await channel.subscribeWithError() } catch { print("[WeddingWeek] live updates unavailable") }
        }
    }

    private static func idString(_ value: AnyJSON) -> String? {
        switch value {
        case .string(let text): return text
        case .integer(let number): return String(number)
        case .double(let number): return String(Int(number))
        default: return nil
        }
    }

    private func ingest(_ photo: WeddingPhoto) {
        withAnimation(.calm) {
            if photo.isCover {
                for index in photos.indices where photos[index].eventID == photo.eventID && photos[index].id != photo.id {
                    photos[index].isCover = false
                }
            }
            if let index = photos.firstIndex(where: { $0.id == photo.id }) {
                photos[index] = photo
            } else {
                photos.append(photo)
            }
        }
        persist()
        if let url = photo.thumbURL { ImageCache.shared.prefetch([url]) }
    }

    private func forget(_ id: String) {
        withAnimation(.calm) { photos.removeAll { $0.id == id } }
        persist()
    }

    // MARK: - Uploading

    /// Stages the reviewed photos as jobs and starts sending them.
    func enqueue(_ prepared: [PreparedWeddingPhoto]) {
        let isCouple = ChatSession.shared.isAdmin
        let guestID = isCouple ? nil : ChatSession.shared.userID?.lower.lowercased()
        if !isCouple, guestID == nil { return }
        let jobs: [WeddingUploadJob] = prepared.compactMap { item in
            guard let eventID = item.eventID else { return nil }
            return WeddingUploadJob(
                id: UUID(),
                weddingID: ActiveWedding.id.lowercased(),
                eventID: eventID,
                caption: item.caption.trimmed.nonEmpty,
                isCover: isCouple && item.isCover,
                takenAt: item.takenAt,
                fullName: item.fullName,
                thumbName: item.thumbName,
                uploaderID: guestID
            )
        }
        guard !jobs.isEmpty else { return }
        // A failed photo left behind joins the new run, so the counts stay honest.
        if !hasActiveJobs { runTotal = queue.count }
        runTotal += jobs.count
        withAnimation(.calm) { queue.append(contentsOf: jobs) }
        WeddingPhotoDisk.saveQueue(queue)
        resumeUploads()
    }

    /// Gives a failed photo three fresh attempts and sends it on its way.
    func retryFailed(_ jobID: UUID) {
        guard let index = queue.firstIndex(where: { $0.id == jobID }) else { return }
        queue[index].attempts = 0
        queue[index].lastError = nil
        WeddingPhotoDisk.saveQueue(queue)
        resumeUploads()
    }

    /// Discards a failed photo and its staged files for good.
    func removeFailed(_ jobID: UUID) {
        guard let job = queue.first(where: { $0.id == jobID }) else { return }
        withAnimation(.calm) { queue.removeAll { $0.id == jobID } }
        WeddingPhotoDisk.saveQueue(queue)
        WeddingPhotoProcessor.discard([job.fullName, job.thumbName])
        if queue.isEmpty { runTotal = 0 }
    }

    /// Called on launch, on return to the foreground, and when the connection returns.
    func resumeUploads() {
        startMonitoring()
        guard hasActiveJobs, !isUploading, isOnline else { return }
        guard WeddingContext.shared.canUploadWeddingPhotos else { return }
        isUploading = true
        beginBackgroundTime()
        Task {
            await drain()
            isUploading = false
            endBackgroundTime()
        }
    }

    private func drain() async {
        while isOnline, hasActiveJobs, let index = queue.firstIndex(where: { !$0.isFailed }) {
            let job = queue[index]
            let outcome = await upload(job)
            // The photo may have been retried or removed while it was in flight.
            guard let current = queue.firstIndex(where: { $0.id == job.id }) else { continue }
            if outcome.ok {
                _ = withAnimation(.calm) { queue.remove(at: current) }
                WeddingPhotoDisk.saveQueue(queue)
                WeddingPhotoProcessor.discard([job.fullName, job.thumbName])
            } else {
                var spent = queue[current]
                spent.attempts += 1
                spent.lastError = outcome.message
                if Self.isRefusal(outcome.message) {
                    // The couple has switched guest photos off: no point trying again.
                    spent.attempts = WeddingUploadJob.maxAttempts
                    notice = "The couple has turned off photo uploads"
                }
                let gaveUp = spent.attempts >= WeddingUploadJob.maxAttempts
                queue[current] = spent
                WeddingPhotoDisk.saveQueue(queue)
                if gaveUp {
                    // Set it aside with a visible failed state; the rest of the batch carries on.
                    BrandHaptics.soft()
                    let reason = spent.lastError ?? "unknown reason"
                    print("[WeddingWeek] gave up on a photo after \(spent.attempts) attempts: \(reason)")
                } else {
                    try? await Task.sleep(for: .seconds(min(pow(2, Double(spent.attempts)), 8)))
                }
            }
        }
        if queue.isEmpty {
            runTotal = 0
            BrandHaptics.tick()
        }
    }

    /// Sends one photo, with a ceiling on how long a single attempt may take.
    private func upload(_ job: WeddingUploadJob) async -> (ok: Bool, message: String?) {
        let work = Task { await self.performUpload(job) }
        let watchdog = Task {
            try? await Task.sleep(for: Self.attemptTimeout)
            work.cancel()
        }
        let outcome = await work.value
        watchdog.cancel()
        return outcome
    }

    private func performUpload(_ job: WeddingUploadJob) async -> (ok: Bool, message: String?) {
        guard let fullURL = WeddingPhotoProcessor.stagedURL(job.fullName),
              let thumbURL = WeddingPhotoProcessor.stagedURL(job.thumbName),
              let full = try? Data(contentsOf: fullURL),
              let thumb = try? Data(contentsOf: thumbURL) else {
            // The staged files are gone; there is nothing left to send.
            return (true, nil)
        }
        let bucket = client.storage.from(WeddingPhoto.bucket)
        let options = FileOptions(contentType: "image/jpeg", upsert: true)
        do {
            try await bucket.upload(job.photoPath, data: full, options: options)
            try await bucket.upload(job.thumbPath, data: thumb, options: options)

            if job.isCover {
                try await clearCover(for: job.eventID)
            }
            let insert = WeddingPhotoInsert(
                wedding_id: job.resolvedWeddingID,
                event_id: job.eventID,
                photo_path: job.photoPath,
                thumb_path: job.thumbPath,
                caption: job.caption,
                taken_at: job.takenAt.map(ChatJSON.isoString),
                is_cover: job.isCover,
                uploaded_by: ChatSession.shared.userID?.lower.lowercased()
            )
            let row: WeddingPhoto = try await client
                .from("event_photos")
                .insert(insert, returning: .representation)
                .select(WeddingPhoto.columns)
                .single()
                .execute()
                .value
            ImageCache.shared.prefetch([row.thumbURL].compactMap { $0 })
            if job.resolvedWeddingID.lowercased() == ActiveWedding.id.lowercased() { ingest(row) }
            return (true, nil)
        } catch {
            let message = Self.describe(error, timedOut: Task.isCancelled)
            // The server's own reason goes to the logs, so a stubborn photo can be diagnosed.
            print("[WeddingWeek] upload attempt failed (job \(job.id.uuidString.prefix(8))): \(message)")
            return (false, message)
        }
    }

    /// The server said no (row-level security / permission), rather than a network hiccup.
    private nonisolated static func isRefusal(_ message: String?) -> Bool {
        guard let text = message?.lowercased() else { return false }
        return text.contains("row-level security") || text.contains("42501")
            || text.contains("403") || text.contains("unauthorized") || text.contains("permission denied")
    }

    /// A short reason for the logs: the timeout that fired, or the error's own words.
    private nonisolated static func describe(_ error: Error, timedOut: Bool) -> String {
        if timedOut || error is CancellationError { return "timed out" }
        let text = error.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return "unknown error" }
        return String(text.prefix(200))
    }

    // MARK: - Managing

    func setCaption(_ text: String, for photo: WeddingPhoto) async -> Bool {
        let clean = text.trimmed.nonEmpty
        return await change(photo) {
            try await self.client.from("event_photos")
                .update(WeddingCaptionChange(caption: clean), returning: .minimal)
                .eq("id", value: photo.id)
                .execute()
            self.mutate(photo.id) { $0.caption = clean }
        }
    }

    func makeCover(_ photo: WeddingPhoto) async {
        _ = await change(photo) {
            try await self.clearCover(for: photo.eventID)
            try await self.client.from("event_photos")
                .update(WeddingCoverChange(is_cover: true), returning: .minimal)
                .eq("id", value: photo.id)
                .execute()
            withAnimation(.calm) {
                for index in self.photos.indices where self.photos[index].eventID == photo.eventID {
                    self.photos[index].isCover = self.photos[index].id == photo.id
                }
            }
        }
    }

    /// Moves a photo to another celebration. It arrives there as an ordinary photo, so the
    /// other event's cover is never doubled; the files keep their original path.
    func move(_ photo: WeddingPhoto, to eventID: String) async {
        guard eventID != photo.eventID else { return }
        _ = await change(photo) {
            try await self.client.from("event_photos")
                .update(WeddingEventChange(event_id: eventID, is_cover: false), returning: .minimal)
                .eq("id", value: photo.id)
                .execute()
            withAnimation(.calm) {
                self.mutate(photo.id) {
                    $0.eventID = eventID
                    $0.isCover = false
                }
            }
        }
    }

    /// Removes both files, then the row, so nothing is left pointing at a missing photo.
    func delete(_ photo: WeddingPhoto) async {
        _ = await change(photo) {
            let paths = [photo.photoPath, photo.thumbPath].compactMap { $0 }.filter { !$0.isEmpty }
            _ = try await self.client.storage.from(WeddingPhoto.bucket).remove(paths: paths)
            try await self.client.from("event_photos")
                .delete(returning: .minimal)
                .eq("id", value: photo.id)
                .execute()
            withAnimation(.calm) { self.photos.removeAll { $0.id == photo.id } }
        }
    }

    // MARK: - Helpers

    private func clearCover(for eventID: String) async throws {
        try await client.from("event_photos")
            .update(WeddingCoverChange(is_cover: false), returning: .minimal)
            .eq("event_id", value: eventID)
            .eq("is_cover", value: true)
            .execute()
    }

    private func change(_ photo: WeddingPhoto, _ work: @escaping () async throws -> Void) async -> Bool {
        guard !busyIDs.contains(photo.id) else { return false }
        busyIDs.insert(photo.id)
        defer { busyIDs.remove(photo.id) }
        do {
            try await work()
            persist()
            BrandHaptics.tick()
            return true
        } catch {
            print("[WeddingWeek] change not saved")
            notice = "That change didn't save. Please check your connection and try again."
            return false
        }
    }

    private func mutate(_ id: String, _ body: (inout WeddingPhoto) -> Void) {
        guard let index = photos.firstIndex(where: { $0.id == id }) else { return }
        body(&photos[index])
    }

    private func persist() {
        WeddingPhotoDisk.savePhotos(photos)
    }

    // MARK: - Connectivity and background time

    private func startMonitoring() {
        guard monitor == nil else { return }
        monitor = Self.makeMonitor { online in
            Task { @MainActor in
                WeddingPhotoStore.shared.connectivityChanged(online)
            }
        }
    }

    private nonisolated static func makeMonitor(onChange: @escaping @Sendable (Bool) -> Void) -> NWPathMonitor {
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { path in
            onChange(path.status == .satisfied)
        }
        monitor.start(queue: DispatchQueue(label: "wedding.photos.connectivity"))
        return monitor
    }

    private func connectivityChanged(_ online: Bool) {
        let cameBack = online && !isOnline
        isOnline = online
        if cameBack { resumeUploads() }
    }

    /// Asks iOS for a little extra time so a run keeps going after the app is put away.
    private func beginBackgroundTime() {
        guard backgroundTask == .invalid else { return }
        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "wedding-photos") {
            Task { @MainActor in WeddingPhotoStore.shared.endBackgroundTime() }
        }
    }

    private func endBackgroundTime() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }
}

/// The list and the upload queue, kept in Application Support.
nonisolated enum WeddingPhotoDisk {
    private static var folder: URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let folder = base.appending(path: "wedding-week", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private static var photosURL: URL? { folder?.appending(path: ActiveWedding.scopedName("photos.json")) }
    private static var queueURL: URL? { folder?.appending(path: "queue.json") }

    static func loadPhotos() -> [WeddingPhoto]? { load(photosURL) }
    static func savePhotos(_ photos: [WeddingPhoto]) { save(photos, to: photosURL) }
    static func loadQueue() -> [WeddingUploadJob]? { load(queueURL) }
    static func saveQueue(_ queue: [WeddingUploadJob]) { save(queue, to: queueURL) }

    private static func load<T: Decodable>(_ url: URL?) -> T? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private static func save<T: Encodable>(_ value: T, to url: URL?) {
        guard let url, let data = try? JSONEncoder().encode(value) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
