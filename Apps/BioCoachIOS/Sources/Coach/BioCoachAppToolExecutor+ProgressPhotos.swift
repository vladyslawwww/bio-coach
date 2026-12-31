import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachToolCatalog {
    static let progressPhotoTools = [
        tool(
            "get_progress_photos",
            "List saved progress photos by date and ID. Use read_progress_photos to see the images.",
            props: [
                "offset": prop("integer", "Index of the first photo to list, newest first. Defaults to 0."),
            ]
        ),
        tool(
            "read_progress_photos",
            "Read actual progress photos for visual comparison.",
            props: [
                "ids": .object([
                    "type": .string("array"),
                    "items": .object(["type": .string("string")]),
                    "description": .string(
                        "One to six photo IDs from get_progress_photos, in comparison order."
                    ),
                ]),
            ],
            required: ["ids"]
        ),
    ]
}

extension BioCoachAppToolExecutor {
    func listProgressPhotos(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        let offset = call.arguments["offset"]?.intValue ?? 0
        guard offset >= 0
        else { return errorOutcome(tool: call.name, message: "Offset must be nonnegative.") }
        do {
            let photos = try await progressPhotoReferences()
            let page = Array(photos.dropFirst(offset).prefix(100))
            let nextOffset = offset + page.count
            return BYOKToolExecutionOutcome(
                output: .object([
                    "photos": .array(page.map(progressPhotoJSON)),
                    "next_offset": nextOffset < photos.count ? .number(Double(nextOffset)) : .null,
                ]),
                actionRecord: CoachToolActionRecord(
                    toolName: call.name, title: "Listed progress photos", detail: "\(page.count) photos"
                )
            )
        } catch {
            return errorOutcome(tool: call.name, message: "Saved progress photos could not be listed.")
        }
    }

    func readProgressPhotos(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        guard UserDefaults.standard.bool(forKey: CoachCalendarPreferences.photosKey) else {
            return errorOutcome(tool: call.name, message: "Enable saved progress photos in Coach Settings.")
        }
        let items = call.arguments["ids"]?.arrayValue ?? []
        let ids = items.compactMap { $0.stringValue.flatMap(UUID.init(uuidString:)) }
        guard
            !reviewOnly, ids.count == items.count, (1 ... 6).contains(ids.count),
            Set(ids).count == ids.count
        else {
            return errorOutcome(
                tool: call.name,
                message: "Provide one to six unique saved progress photo IDs."
            )
        }
        do {
            let available = try await progressPhotoReferences()
            let requested = ids.compactMap { id in available.first { $0.id == id } }
            guard requested.count == ids.count else {
                return errorOutcome(tool: call.name, message: "A photo is no longer linked to a check-in.")
            }
            guard !Task.isCancelled else {
                return errorOutcome(
                    tool: call.name,
                    message: "Progress photo is unavailable or the request was cancelled."
                )
            }
            let attachments = try await progressPhotoAttachments(requested)
            guard
                UserDefaults.standard.bool(forKey: CoachCalendarPreferences.photosKey),
                !Task.isCancelled
            else {
                return errorOutcome(
                    tool: call.name,
                    message: "Saved progress photos are no longer available."
                )
            }
            return sharedPhotoOutcome(call, requested: requested, attachments: attachments)
        } catch {
            return errorOutcome(
                tool: call.name,
                message: "A selected progress photo is unavailable on this device."
            )
        }
    }

    private func progressPhotoAttachments(_ photos: [ProgressPhotoReference]) async throws
        -> [CoachChatAttachment]
    {
        var attachments: [CoachChatAttachment] = []
        for photo in photos {
            let data = try await measurements.photoStore.load(photo.id)
            guard let attachment = CoachImageEncoder.encodeJPEGAttachment(from: data) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            attachments.append(attachment)
        }
        try Task.checkCancellation()
        return attachments
    }

    private func sharedPhotoOutcome(
        _ call: BYOKToolCall, requested: [ProgressPhotoReference], attachments: [CoachChatAttachment]
    ) -> BYOKToolExecutionOutcome {
        BYOKToolExecutionOutcome(
            output: .object(["photos_in_attachment_order": .array(requested.map(progressPhotoJSON))]),
            actionRecord: CoachToolActionRecord(
                toolName: call.name, title: "Shared progress photos", detail: "\(attachments.count) photos"
            ),
            attachments: attachments
        )
    }

    private func progressPhotoReferences() async throws -> [ProgressPhotoReference] {
        let snapshot = try await measurements.repository.snapshot()
        return snapshot.checkIns.sorted(by: { $0.scheduledAt > $1.scheduledAt }).flatMap { checkIn in
            checkIn.progressPhotoIDs.map {
                ProgressPhotoReference(id: $0, checkInID: checkIn.id, capturedAt: checkIn.scheduledAt)
            }
        }
    }

    private func progressPhotoJSON(_ photo: ProgressPhotoReference) -> BYOKJSONValue {
        .object([
            "id": .string(photo.id.uuidString),
            "check_in_id": .string(photo.checkInID.uuidString),
            "check_in_date": .string(photo.capturedAt.ISO8601Format()),
        ])
    }
}
