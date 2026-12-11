//
//  ExerciseDetailPreviews.swift
//  SportiliApp
//
//  Xcode previews for the exercise detail screen.
//

import SwiftUI
import UIKit
import SwiftToast
import Charts

#Preview("Esercizio View") {
    NavigationStack {
        let exercise = PreviewData.singleExercise
        let previewModel = ExerciseDetailViewModel(
            userCode: "preview",
            autoObserve: false,
            initialData: PreviewData.exerciseData(for: exercise)
        )
        EsercizioView(
            giornoId: PreviewData.giorno.id,
            gruppoId: PreviewData.gruppo.id,
            esercizioId: exercise.id,
            esercizio: exercise,
            userCode: "preview",
            viewModel: previewModel,
            autoLoadImage: false
        )
    }
}

#Preview("Weight Chart") {
    let chartData = PreviewData.weightLogs.enumerated().map { index, log in
        UniformLog(id: index, index: index, date: log.date, weight: log.weight)
    }
    return WeightChartView(data: chartData, dateFormatter: EsercizioView.summaryDateFormatter)
        .frame(height: 240)
        .padding()
}

#Preview("Full Screen Image") {
    let image = UIImage(systemName: "figure.strengthtraining.traditional") ?? UIImage()
    return FullScreenImageView(image: image)
}
