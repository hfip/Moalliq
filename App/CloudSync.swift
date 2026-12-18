import Foundation

/// لقطة بيانات معلّق القابلة لمزامنة iCloud بين آيفون وApple TV.
///
/// لا تحتوي كلمات مرور Xtream ولا قيمة توكن الصوتيات أبداً؛ هذان
/// في Keychain القابلة لمزامنة iCloud Keychain فقط. روابط قوائم M3U
/// وروابط أصوات المكتبات تُحفظ كما أدخلها المستخدم لأنها بياناته
/// المطلوب نقلها بين أجهزته، ولا تُكتب في سجل المشاكل.
struct CloudSyncSnapshot: Codable, Equatable {
    var schemaVersion = 1
    var updatedAt: Date
    var sources: [IPTVSource]
    var defaultVideoSourceId: UUID?
    var defaultAudioSourceId: UUID?
    var setups: [MatchSetup]
    var favoriteChannels: [SavedChannel]
    var recentChannels: [SavedChannel]
    var audioLibraries: [AudioFileLibrary]
    var videoEngineKind: String
    var audioEngineKind: String
    var singleConnectionMode: Bool
    var autoRecheckEnabled: Bool
    var showAllProgrammes: Bool
    var originalVolume: Double
    var commentaryVolume: Double
    var isOriginalMuted: Bool
    var audioTokenParameterName: String
    var tombstones: [String: Date]
}

/// مزامنة iCloud عبر NSUbiquitousKeyValueStore.
///
/// حدود KVS: نحو 1 MB إجمالاً و1024 مفتاحاً. اللقطة JSON مضغوطة
/// ومجزأة إلى قطع 200 KB بمفاتيح قليلة، وسقفها الآمن 920 KB.
/// مكتبة الأصوات المعتادة (عشرات الروابط) أصغر من ذلك بكثير؛ إن
/// تجاوزت المكتبات وحدها السقف تُزامَن بقية البيانات ويُقال ذلك
/// صراحة في الحالة بدل اقتطاع صامت. لا مخطط CloudKit يحتاج نشراً،
/// وغياب قدرة iCloud في التوقيع يجعل الحالة «غير متاحة» ويبقى
/// التطبيق محلياً دون أي كراش.
@MainActor
extension MatchEngine {
    private enum CloudKeys {
        static let manifest = "moalliq.cloud.v1.manifest"
        static let chunkPrefix = "moalliq.cloud.v1.chunk."
        static let maxCompressedBytes = 920_000
        static let chunkBytes = 200_000
    }

    private struct CloudManifest: Codable {
        var updatedAt: Date
        var chunkCount: Int
        var byteCount: Int
        var checksum: String
        var audioLibrariesOmittedForSize: Bool
    }

    // MARK: - حالة وتفعيل

    var cloudSyncAvailable: Bool {
        FileManager.default.ubiquityIdentityToken != nil
    }

    func handleCloudSyncToggle() {
        userDefaults.set(cloudSyncEnabled, forKey: "moalliq.cloudSyncEnabled")
        if cloudSyncEnabled {
            migrateSecretsToSynchronizableKeychain()
            Task { await synchronizeCloudNow(reason: "تفعيل") }
        } else {
            cloudSyncTask?.cancel()
            setCloudSyncStatus("مزامنة iCloud متوقفة؛ بياناتك محلية على هذا الجهاز.")
        }
    }

    func startCloudSyncIfEnabled() {
        observeCloudChanges()
        guard cloudSyncEnabled else {
            setCloudSyncStatus("مزامنة iCloud متوقفة؛ بياناتك محلية على هذا الجهاز.")
            return
        }
        migrateSecretsToSynchronizableKeychain()
        Task { await synchronizeCloudNow(reason: "إقلاع") }
    }

    private func observeCloudChanges() {
        guard cloudObserverToken == nil else { return }
        cloudObserverToken = NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: NSUbiquitousKeyValueStore.default,
            queue: .main
        ) { [weak self] notification in
            let changed = notification.userInfo?[
                NSUbiquitousKeyValueStoreChangedKeysKey] as? [String] ?? []
            guard changed.contains(CloudKeys.manifest) else { return }
            Task { @MainActor [weak self] in
                await self?.synchronizeCloudNow(reason: "تغيير خارجي")
            }
        }
    }

    /// كلمات المرور والتوكن تُرحَّل لنسخ Keychain قابلة للمزامنة.
    /// القيم لا تمر بـ KVS ولا السجل ولا الواجهة.
    private func migrateSecretsToSynchronizableKeychain() {
        for source in sources where source.kind == .xtream {
            if let password = KeychainStore.load(sourceId: source.id) {
                KeychainStore.save(password: password, sourceId: source.id)
            }
        }
        if let token = AudioTokenStore.load() {
            AudioTokenStore.save(token)
        }
    }

    // MARK: - تغيّر محلي وحذف

    /// يُستدعى بعد كل حفظ محلي للبيانات القابلة للمزامنة؛ رفع
    /// مؤجل قصير يجمع التغييرات المتتالية في لقطة واحدة.
    func cloudSyncLocalChanged() {
        guard cloudSyncReady, !applyingCloudSnapshot else { return }
        let now = Date()
        setCloudLocalUpdatedAt(now)
        userDefaults.set(now.timeIntervalSince1970,
                     forKey: "moalliq.cloudLocalUpdatedAt")
        guard cloudSyncEnabled else { return }
        cloudSyncTask?.cancel()
        cloudSyncTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard let self, !Task.isCancelled else { return }
            await self.synchronizeCloudNow(reason: "تغيير محلي")
        }
    }

    /// طابع حذف يمنع عودة عنصر محذوف من جهاز آخر عند الدمج الاتحادي.
    func recordCloudTombstone(_ key: String) {
        var updated = cloudTombstones
        updated[key] = Date()
        // إبقاء أحدث 500 طابع فقط حتى لا تكبر اللقطة بلا حد.
        if updated.count > 500 {
            let kept = updated.sorted { $0.value > $1.value }.prefix(500)
            updated = Dictionary(uniqueKeysWithValues: kept.map { ($0.key, $0.value) })
        }
        setCloudTombstones(updated)
        persistCloudTombstones()
    }

    func clearCloudTombstone(_ key: String) {
        guard cloudTombstones[key] != nil else { return }
        var updated = cloudTombstones
        updated.removeValue(forKey: key)
        setCloudTombstones(updated)
        persistCloudTombstones()
    }

    private func persistCloudTombstones() {
        if let data = try? JSONEncoder().encode(cloudTombstones) {
            userDefaults.set(data, forKey: "moalliq.cloudTombstones")
        }
    }

    // MARK: - المزامنة

    func synchronizeCloudNow(reason: String) async {
        guard cloudSyncEnabled else {
            setCloudSyncStatus("مزامنة iCloud متوقفة؛ بياناتك محلية على هذا الجهاز.")
            return
        }
        guard cloudSyncAvailable else {
            setCloudSyncStatus("iCloud غير متاح: تأكد من تسجيل الدخول إلى iCloud وأن توقيع التطبيق يحمل قدرة iCloud في App ID وملف التهيئة. التطبيق يعمل محلياً كالمعتاد.")
            return
        }
        guard !isCloudSyncing else { return }
        setIsCloudSyncing(true)
        defer { setIsCloudSyncing(false) }

        let store = NSUbiquitousKeyValueStore.default
        store.synchronize()

        let local = makeCloudSnapshot()
        var merged = local
        if let remote = readCloudSnapshot(from: store) {
            // أول تفعيل وكل دمج لاحق: اتحاد لا استبدال، فلا يُمسح
            // المحلي بلقطة جهاز آخر ولا العكس.
            merged = mergeCloudSnapshots(local: local, remote: remote)
            if merged != local {
                applyCloudSnapshot(merged)
            }
        }

        let uploaded = writeCloudSnapshot(merged, to: store)
        if uploaded.ok {
            let now = Date()
            setCloudLastSyncAt(now)
            userDefaults.set(now.timeIntervalSince1970,
                         forKey: "moalliq.cloudLastSyncAt")
            setCloudSyncStatus(uploaded.audioOmitted
                ? "تمت مزامنة الاشتراكات والإعدادات، لكن مكتبات الأصوات أكبر من حد iCloud Key-Value (نحو 1 MB) فبقيت محلية. قلّل عدد الأصوات المحفوظة لمزامنتها."
                : "تمت المزامنة مع iCloud (\(reason)). الاشتراكات والإعدادات والأصوات المحفوظة تصل أجهزتك الأخرى؛ كلمات المرور والتوكن عبر iCloud Keychain فقط.")
            ProblemLog.shared.log("iCloud", "اكتملت مزامنة (\(reason))")
        } else {
            setCloudSyncStatus("تعذّرت كتابة بيانات iCloud الآن؛ بياناتك المحلية سليمة وستُعاد المحاولة عند التغيير التالي أو بزر «مزامنة الآن».")
            ProblemLog.shared.log("iCloud", "تعذّرت كتابة لقطة المزامنة")
        }
    }

    private func makeCloudSnapshot() -> CloudSyncSnapshot {
        // الأصوات المحلية المنسوخة من ملف جهاز لا معنى لنقل مسارها؛
        // تُزامَن الأصوات ذات الروابط كما أدخلها المستخدم فقط.
        let remoteLibraries: [AudioFileLibrary] = audioLibraries.compactMap { library in
            var copy = library
            copy.voices = library.voices.compactMap { voice in
                guard let url = voice.urlString, !url.isEmpty else { return nil }
                var remote = voice
                remote.localRelativePath = nil
                return remote
            }
            return copy.voices.isEmpty ? nil : copy
        }
        return CloudSyncSnapshot(
            updatedAt: cloudLocalUpdatedAt ?? Date(),
            sources: sources,
            defaultVideoSourceId: defaultVideoSourceId,
            defaultAudioSourceId: defaultAudioSourceId,
            setups: setups,
            favoriteChannels: Array(favoriteChannels.prefix(500)),
            recentChannels: Array(recentChannels.prefix(50)),
            audioLibraries: remoteLibraries,
            videoEngineKind: videoEngineKind.rawValue,
            audioEngineKind: audioEngineKind.rawValue,
            singleConnectionMode: singleConnectionMode,
            autoRecheckEnabled: autoRecheckEnabled,
            showAllProgrammes: showAllProgrammes,
            originalVolume: originalVolume,
            commentaryVolume: commentaryVolume,
            isOriginalMuted: isOriginalMuted,
            audioTokenParameterName: audioTokenParameterName,
            tombstones: cloudTombstones
        )
    }

    // MARK: - الدمج

    private func mergeCloudSnapshots(local: CloudSyncSnapshot,
                                     remote: CloudSyncSnapshot) -> CloudSyncSnapshot {
        let remoteNewer = remote.updatedAt > local.updatedAt
        var tombstones = local.tombstones
        for (key, date) in remote.tombstones {
            if let existing = tombstones[key] {
                tombstones[key] = max(existing, date)
            } else {
                tombstones[key] = date
            }
        }
        func deleted(_ key: String) -> Bool { tombstones[key] != nil }

        // مصادر أُضيفت على الجهازين منفصلة بمعرّفين مختلفين تُدمج
        // بمطابقة الخادم والمستخدم أو رابط القائمة، وتُعاد كتابة
        // مراجع اللقطة البعيدة إلى المعرّف المحلي.
        var remap: [UUID: UUID] = [:]
        var mergedSources = local.sources
        for remoteSource in remote.sources {
            if deleted("source:\(remoteSource.id.uuidString)") { continue }
            if let index = mergedSources.firstIndex(where: { $0.id == remoteSource.id }) {
                if remoteNewer {
                    var winner = remoteSource
                    winner.maxConnections = remoteSource.maxConnections
                        ?? mergedSources[index].maxConnections
                    mergedSources[index] = winner
                } else if mergedSources[index].maxConnections == nil {
                    mergedSources[index].maxConnections = remoteSource.maxConnections
                }
            } else if let twin = mergedSources.first(where: {
                Self.sameSourceIdentity($0, remoteSource)
            }) {
                remap[remoteSource.id] = twin.id
            } else {
                mergedSources.append(remoteSource)
            }
        }
        mergedSources.removeAll { deleted("source:\($0.id.uuidString)") }
        let sourceIds = Set(mergedSources.map { $0.id })
        func mapped(_ id: UUID?) -> UUID? {
            guard let id else { return nil }
            let value = remap[id] ?? id
            return sourceIds.contains(value) ? value : nil
        }

        var mergedSetups = local.setups
        for remoteSetup in remote.setups {
            if deleted("setup:\(remoteSetup.id.uuidString)") { continue }
            var setup = remoteSetup
            let mappedVideoSourceId = mapped(setup.videoRef?.sourceId)
            setup.videoRef?.sourceId = mappedVideoSourceId
            let mappedAudioSourceId = mapped(setup.audioRef?.sourceId)
            setup.audioRef?.sourceId = mappedAudioSourceId
            if let index = mergedSetups.firstIndex(where: { $0.id == setup.id }) {
                if remoteNewer { mergedSetups[index] = setup }
            } else if let index = mergedSetups.firstIndex(where: { $0.name == setup.name }) {
                if remoteNewer { mergedSetups[index] = setup }
            } else {
                mergedSetups.append(setup)
            }
        }
        mergedSetups.removeAll { deleted("setup:\($0.id.uuidString)") }

        func mergedSaved(_ localItems: [SavedChannel],
                         _ remoteItems: [SavedChannel],
                         prefix: String, limit: Int) -> [SavedChannel] {
            var result = localItems
            var seen = Set(result.map { $0.id })
            for item in remoteItems {
                var mappedItem = item
                guard let sourceId = mapped(item.sourceId) else { continue }
                mappedItem.sourceId = sourceId
                if deleted("\(prefix):\(mappedItem.id)") { continue }
                if seen.insert(mappedItem.id).inserted {
                    result.append(mappedItem)
                }
            }
            result.removeAll { deleted("\(prefix):\($0.id)") }
            return Array(result.prefix(limit))
        }

        var mergedLibraries = local.audioLibraries
        for remoteLibrary in remote.audioLibraries {
            if deleted("library:\(remoteLibrary.id.uuidString)") { continue }
            if let index = mergedLibraries.firstIndex(where: { $0.id == remoteLibrary.id }) {
                var voices = mergedLibraries[index].voices
                let known = Set(voices.map { $0.id })
                let knownURLs = Set(voices.compactMap { $0.urlString })
                for voice in remoteLibrary.voices
                where !known.contains(voice.id)
                    && !(voice.urlString.map { knownURLs.contains($0) } ?? false) {
                    voices.append(voice)
                }
                mergedLibraries[index].voices = voices
            } else if let index = mergedLibraries.firstIndex(where: {
                $0.name == remoteLibrary.name && $0.origin == remoteLibrary.origin
            }) {
                var voices = mergedLibraries[index].voices
                let knownURLs = Set(voices.compactMap { $0.urlString })
                for voice in remoteLibrary.voices
                where !(voice.urlString.map { knownURLs.contains($0) } ?? false) {
                    voices.append(voice)
                }
                mergedLibraries[index].voices = voices
            } else {
                mergedLibraries.append(remoteLibrary)
            }
        }
        mergedLibraries.removeAll { deleted("library:\($0.id.uuidString)") }

        // الإعدادات المفردة: الأحدث طابعاً يفوز، والعناصر اتحاد دائماً.
        let scalars = remoteNewer ? remote : local
        return CloudSyncSnapshot(
            updatedAt: max(local.updatedAt, remote.updatedAt),
            sources: mergedSources,
            defaultVideoSourceId: mapped(scalars.defaultVideoSourceId)
                ?? mapped(local.defaultVideoSourceId)
                ?? mapped(remote.defaultVideoSourceId),
            defaultAudioSourceId: mapped(scalars.defaultAudioSourceId)
                ?? mapped(local.defaultAudioSourceId)
                ?? mapped(remote.defaultAudioSourceId),
            setups: mergedSetups,
            favoriteChannels: mergedSaved(local.favoriteChannels,
                                          remote.favoriteChannels,
                                          prefix: "favorite", limit: 500),
            recentChannels: mergedSaved(local.recentChannels,
                                        remote.recentChannels,
                                        prefix: "recent", limit: 50),
            audioLibraries: mergedLibraries,
            videoEngineKind: scalars.videoEngineKind,
            audioEngineKind: scalars.audioEngineKind,
            singleConnectionMode: scalars.singleConnectionMode,
            autoRecheckEnabled: scalars.autoRecheckEnabled,
            showAllProgrammes: scalars.showAllProgrammes,
            originalVolume: scalars.originalVolume,
            commentaryVolume: scalars.commentaryVolume,
            isOriginalMuted: scalars.isOriginalMuted,
            audioTokenParameterName: scalars.audioTokenParameterName,
            tombstones: tombstones
        )
    }

    private static func sameSourceIdentity(_ lhs: IPTVSource,
                                           _ rhs: IPTVSource) -> Bool {
        guard lhs.kind == rhs.kind else { return false }
        switch lhs.kind {
        case .xtream:
            return lhs.host == rhs.host && lhs.username == rhs.username
        case .m3u:
            return lhs.playlistURL == rhs.playlistURL
        }
    }

    private func applyCloudSnapshot(_ snapshot: CloudSyncSnapshot) {
        applyingCloudSnapshot = true
        defer { applyingCloudSnapshot = false }

        setSources(snapshot.sources)
        replaceSetups(snapshot.setups)
        setFavoriteChannels(snapshot.favoriteChannels)
        setRecentChannels(snapshot.recentChannels)
        setCloudTombstones(snapshot.tombstones)
        persistCloudTombstones()

        // مكتبات محلية بأصوات ملفات منسوخة لا تُمسح: اللقطة تحمل
        // الأصوات ذات الروابط فقط، والدمج أبقى المحلي في القائمة.
        let localOnly = audioLibraries.filter { library in
            !snapshot.audioLibraries.contains { $0.id == library.id }
                && library.voices.contains { $0.localRelativePath != nil }
        }
        audioLibraries = snapshot.audioLibraries + localOnly
        AudioLibraryStore.save(audioLibraries)

        setDefaultSource(snapshot.defaultVideoSourceId, kind: .video)
        setDefaultSource(snapshot.defaultAudioSourceId, kind: .audio)
        setEngineKindFromCloud(snapshot.videoEngineKind, kind: .video)
        setEngineKindFromCloud(snapshot.audioEngineKind, kind: .audio)
        singleConnectionMode = snapshot.singleConnectionMode
        autoRecheckEnabled = snapshot.autoRecheckEnabled
        showAllProgrammes = snapshot.showAllProgrammes
        originalVolume = min(max(snapshot.originalVolume, 0), 1)
        commentaryVolume = min(max(snapshot.commentaryVolume, 0), 1)
        if originalVolume > 0 { setLastOriginalVolume(originalVolume) }
        setOriginalMutedFromCloud(snapshot.isOriginalMuted)
        setAudioTokenParameterNameValue(
            snapshot.audioTokenParameterName.isEmpty
                ? "token" : snapshot.audioTokenParameterName)
        userDefaults.set(audioTokenParameterName,
                     forKey: "moalliq.audioTokenParameterName")
        userDefaults.set(originalVolume, forKey: "moalliq.originalVolume")
        userDefaults.set(commentaryVolume, forKey: "moalliq.commentaryVolume")

        persistCloudLocalCopies()
        applyVolumes()
        setCloudLocalUpdatedAt(snapshot.updatedAt)
        userDefaults.set(snapshot.updatedAt.timeIntervalSince1970,
                     forKey: "moalliq.cloudLocalUpdatedAt")
        setHasAudioToken(AudioTokenStore.load() != nil)
    }

    private func persistCloudLocalCopies() {
        let encoder = JSONEncoder()
        if let data = try? encoder.encode(sources) {
            userDefaults.set(data, forKey: sourcesDefaultsKey)
        }
        if let data = try? encoder.encode(setups) {
            userDefaults.set(data, forKey: setupsDefaultsKey)
        }
        if let data = try? encoder.encode(favoriteChannels) {
            userDefaults.set(data, forKey: favoritesDefaultsKey)
        }
        if let data = try? encoder.encode(recentChannels) {
            userDefaults.set(data, forKey: recentChannelsDefaultsKey)
        }
    }

    // MARK: - قراءة وكتابة KVS مجزأة

    private func readCloudSnapshot(
        from store: NSUbiquitousKeyValueStore
    ) -> CloudSyncSnapshot? {
        guard let manifestData = store.data(forKey: CloudKeys.manifest),
              manifestData.count <= 10_000,
              let manifest = try? JSONDecoder().decode(
                CloudManifest.self, from: manifestData),
              manifest.chunkCount >= 1, manifest.chunkCount <= 8,
              manifest.byteCount >= 1,
              manifest.byteCount <= CloudKeys.maxCompressedBytes else {
            return nil
        }
        var compressed = Data()
        for index in 0..<manifest.chunkCount {
            guard let chunk = store.data(
                forKey: CloudKeys.chunkPrefix + String(index)),
                  !chunk.isEmpty,
                  chunk.count <= CloudKeys.chunkBytes else {
                return nil
            }
            compressed.append(chunk)
        }
        guard compressed.count == manifest.byteCount,
              Self.checksum(compressed) == manifest.checksum,
              let json = try? (compressed as NSData)
                .decompressed(using: .zlib) as Data,
              json.count <= 10_000_000,
              let snapshot = try? JSONDecoder().decode(
                CloudSyncSnapshot.self, from: json),
              snapshot.schemaVersion == 1 else {
            return nil
        }
        return snapshot
    }

    private func writeCloudSnapshot(
        _ snapshot: CloudSyncSnapshot,
        to store: NSUbiquitousKeyValueStore
    ) -> (ok: Bool, audioOmitted: Bool) {
        func encoded(_ value: CloudSyncSnapshot) -> Data? {
            guard let json = try? JSONEncoder().encode(value),
                  let compressed = try? (json as NSData)
                    .compressed(using: .zlib) as Data else {
                return nil
            }
            return compressed
        }
        var payload = snapshot
        var audioOmitted = false
        guard var compressed = encoded(payload) else { return (false, false) }
        if compressed.count > CloudKeys.maxCompressedBytes {
            payload.audioLibraries = []
            audioOmitted = true
            guard let core = encoded(payload),
                  core.count <= CloudKeys.maxCompressedBytes else {
                return (false, true)
            }
            compressed = core
        }
        let chunks = stride(from: 0, to: compressed.count,
                            by: CloudKeys.chunkBytes).map { start in
            compressed.subdata(in: start..<min(
                start + CloudKeys.chunkBytes, compressed.count))
        }
        for (index, chunk) in chunks.enumerated() {
            store.set(chunk, forKey: CloudKeys.chunkPrefix + String(index))
        }
        // حذف قطع لقطة أقدم أطول، ثم البيان أخيراً حتى لا يقرأ جهاز
        // آخر بياناً جديداً بقطع لم تصل بعد.
        for index in chunks.count..<8 {
            store.removeObject(forKey: CloudKeys.chunkPrefix + String(index))
        }
        let manifest = CloudManifest(
            updatedAt: payload.updatedAt,
            chunkCount: chunks.count,
            byteCount: compressed.count,
            checksum: Self.checksum(compressed),
            audioLibrariesOmittedForSize: audioOmitted)
        guard let manifestData = try? JSONEncoder().encode(manifest) else {
            return (false, audioOmitted)
        }
        store.set(manifestData, forKey: CloudKeys.manifest)
        return (store.synchronize(), audioOmitted)
    }

    private static func checksum(_ data: Data) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in data {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        return String(hash, radix: 16)
    }
}
