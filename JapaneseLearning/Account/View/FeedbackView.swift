//
//  FeedbackView.swift
//  JapaneseLearning
//
//  Created by 宇都宮　誠 on 2026/12/11.
//

import SwiftUI
import PhotosUI

struct FeedbackView: View {
    private enum FeedbackCategory: String, CaseIterable, Identifiable {
        case bug
        case suggestion
        case question
        case other

        var id: Self { self }

        var title: LocalizedStringKey {
            switch self {
                case .bug: "不具合の報告"
                case .suggestion: "要望・提案"
                case .question: "使い方の質問"
                case .other: "その他"
            }
        }
    }

    @State private var category: FeedbackCategory = .suggestion
    @State private var content = ""
    @State private var selectedItem: PhotosPickerItem?
    @State private var selectedImage: UIImage?
    @State private var isLoadingImage = false
    @State private var showImageError = false
    @State private var showImagePreview = false
    @State private var showSubmissionUnavailable = false

    var body: some View {
        List {
            Section {
                Picker("種別", selection: $category) {
                    ForEach(FeedbackCategory.allCases) { category in
                        Text(category.title).tag(category)
                    }
                }
            }

            Section("内容") {
                TextField("アプリについてのご意見やご要望をお聞かせください。", text: $content, axis: .vertical)
                    .lineLimit(4...8)
            }

            Section {
                attachmentView
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
            } header: {
                Text("画像（任意）")
            } footer: {
                Text("画面のスクリーンショットなどを添付できます。")
            }
        }
        .contentMargins(.top, 20, for: .scrollContent)
        .navigationTitle("ご意見・提案・要望")
        .navigationBarTitleDisplayMode(.large)
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button {
                    showSubmissionUnavailable = true
                } label: {
                    Image(systemName: "checkmark")
                }
                .accessibilityLabel("送信")
                .disabled(content.isWhitespaceOrNewLine || isLoadingImage)
            }
        }
        .task(id: selectedItem) {
            await loadSelectedImage()
        }
        .sheet(isPresented: $showImagePreview) {
            NavigationStack {
                if let selectedImage {
                    Image(uiImage: selectedImage)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(12)
                        .navigationTitle("画像プレビュー")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button {
                                    showImagePreview = false
                                } label: {
                                    Image(systemName: "xmark")
                                }
                                .accessibilityLabel("閉じる")
                            }
                        }
                }
            }
        }
        .alert("画像を読み込めませんでした", isPresented: $showImageError) {
            Button("OK", role: .cancel) {}
        }
        .alert("送信機能は準備中です", isPresented: $showSubmissionUnavailable) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("入力された内容はまだ送信されていません。")
        }
    }

    private var attachmentView: some View {
        HStack(alignment: .top, spacing: 0) {
            if isLoadingImage {
                ProgressView()
                    .frame(width: 110, height: 110)
                    .background(.background, in: .rect(cornerRadius: 12))
            } else if let selectedImage {
                Button {
                    showImagePreview = true
                } label: {
                    Image(uiImage: selectedImage)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 110, height: 110)
                        .background(.background)
                        .clipShape(.rect(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("画像をプレビュー")

                Button {
                    selectedItem = nil
                    self.selectedImage = nil
                    isLoadingImage = false
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(.white, Color.gray.opacity(0.45))
                        .frame(width: 44, height: 44, alignment: .top)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("画像を削除")
            } else {
                PhotosPicker(selection: $selectedItem, matching: .images) {
                    Image(systemName: "plus")
                        .font(.system(size: 25, weight: .medium))
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 110, height: 110)
                        .background(.background, in: .rect(cornerRadius: 12))
                        .overlay {
                            RoundedRectangle(cornerRadius: 12)
                                .strokeBorder(.secondary.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("画像を追加")
            }

            Spacer(minLength: 0)
        }
    }

    private func loadSelectedImage() async {
        guard let item = selectedItem else {
            isLoadingImage = false
            return
        }

        isLoadingImage = true
        defer {
            if !Task.isCancelled {
                isLoadingImage = false
            }
        }

        do {
            let data = try await item.loadTransferable(type: Data.self)
            guard !Task.isCancelled, selectedItem == item else { return }

            if let data, let image = UIImage(data: data) {
                selectedImage = image
            } else {
                selectedItem = nil
                showImageError = true
            }
        } catch {
            guard !Task.isCancelled, selectedItem == item else { return }
            selectedItem = nil
            showImageError = true
        }
    }
}
