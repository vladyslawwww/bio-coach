import BioCoachPersistence

extension PortableBackupViewModel {
    func prepareExport() async {
        do {
            let data = try await repository.exportData(
                includeProgressPhotos: includeProgressPhotos,
                includeExercisePhotos: includeEquipmentPhotos
            )
            document = PortableBackupDocument(data: data)
            isExporting = true
            errorMessage = nil
        } catch {
            errorMessage = "Could not prepare the backup. Try again."
        }
    }
}
