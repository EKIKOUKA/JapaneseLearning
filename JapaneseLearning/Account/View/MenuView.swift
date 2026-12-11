//
//  MenuView.swift
//  JapaneseLearning
//
//  Created by Makoto on 2026/10/05.
//

import SwiftUI
import AuthenticationServices

struct MenuView: View {
    @Environment(AppleAccountStore.self) private var accountStore
    @Environment(AppNavigationStore.self) private var navigationStore
    @State private var rawNonce = ""
    @State private var showingDeleteConfirmation = false

    var body: some View {
        @Bindable var navigationStore = navigationStore

        NavigationStack {
            List {
                Section {
                    if accountStore.isSignedIn {
                        accountSummary
                    } else {
                        signInView
                    }
                }

                if accountStore.isSignedIn {
                    Section("クレジット") {
                        NavigationLink {
                            ChargeView()
                        } label: {
                            Label("クレジットをチャージ", systemImage: "plus.circle")
                        }
                        NavigationLink {
                            CreditUsageHistoryView()
                        } label: {
                            Label("クレジットの利用履歴", systemImage: "clock.arrow.circlepath")
                        }
                        NavigationLink {
                            CreditChargeHistoryView()
                        } label: {
                            Label("クレジットのチャージ履歴", systemImage: "receipt")
                        }
                    }
                }

                Section("アプリ情報") {
                    NavigationLink {
                        PrivacyPolicyView()
                    } label: {
                        Label("プライバシーポリシー", systemImage: "hand.raised")
                    }
                    NavigationLink {
                        LicensesView()
                    } label: {
                        Label("ライセンス", systemImage: "doc.text")
                    }
                    AppVersionCheckView()
                }

                if accountStore.isSignedIn {
                    Section("サポート") {
                        NavigationLink {
                            FeedbackView()
                        } label: {
                            Label("ご意見・提案・要望", systemImage: "bubble.left")
                        }
                    }

                    Section("アカウント管理") {
                        NavigationLink {
                            LoginSessionsView()
                        } label: {
                            Label("ログイン中の端末", systemImage: "laptopcomputer.and.iphone")
                        }
                        
                        Button(role: .confirm) {
                            Task {
                                await accountStore.signOut()
                            }
                        } label: {
                            Label("ログアウト", systemImage: "rectangle.portrait.and.arrow.right")
                        }
                        .disabled(accountStore.isAccountOperationBlocked)

                        Button(role: .destructive) {
                            showingDeleteConfirmation = true
                        } label: {
                            Label {
                                Text("アカウントを削除")
                            } icon: {
                                Image(systemName: "trash")
                                    .foregroundStyle(.red)
                            }
                        }
                        .disabled(accountStore.isAccountOperationBlocked)
                    }
                }
            }
            .navigationDestination(isPresented: $navigationStore.showsAutomaticCharge) {
                AutomaticChargeView()
            }
            .navigationTitle("メニュー")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        AppSettingsView()
                    } label: {
                        Image(systemName: "gear")
                    }
                    .accessibilityLabel("アプリ設定")
                }
            }
            .task {
                await accountStore.refreshCredentialState()
            }
            .alert("アカウントを削除しますか？", isPresented: $showingDeleteConfirmation) {
                Button("アカウントを削除", role: .destructive) {
                    Task {
                        await accountStore.deleteAccount()
                    }
                }

                Button("キャンセル", role: .cancel) {}
            } message: {
                Text("本アプリのアカウントとクレジット残高を削除し、Apple との連携を解除します。この操作は取り消せません。")
            }
            .alert("アカウント操作に失敗しました", isPresented: Binding(
                get: { accountStore.signInError != nil },
                set: { if !$0 { accountStore.clearSignInError() } }
            )) {
                Button("閉じる", role: .cancel) {
                    accountStore.clearSignInError()
                }
            } message: {
                Text(accountStore.signInError ?? "")
            }
            .alert("アカウントを削除しました", isPresented: Binding(
                get: { accountStore.accountNotice != nil },
                set: { if !$0 { accountStore.clearAccountNotice() } }
            )) {
                Button("閉じる", role: .cancel) {
                    accountStore.clearAccountNotice()
                }
            } message: {
                Text(accountStore.accountNotice ?? "")
            }
        }
        .disabled(accountStore.isManagingAccount)
        .overlay {
            if accountStore.isManagingAccount {
                ZStack {
                    Color.black.opacity(0.2)
                        .ignoresSafeArea()

                    ProgressLoadingView()
                        .frame(minWidth: 180, minHeight: 160)
                }
                .accessibilityAddTraits(.isModal)
            }
        }
    }

    private var signInView: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("ログインしていません", systemImage: "person.crop.circle")
                .font(.headline)

            Text("Apple でログインして、クレジットのチャージや AI 解説を利用できます。")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            SignInWithAppleButton(
                .signIn,
                onRequest: { request in
                    rawNonce = accountStore.makeNonce()
                    request.nonce = accountStore.hashedNonce(rawNonce)
                },
                onCompletion: { result in
                    let nonce = accountStore.hashedNonce(rawNonce)
                    Task { await accountStore.handleAuthorization(result, hashedNonce: nonce) }
                }
            )
            .signInWithAppleButtonStyle(.black)
            .frame(height: 48)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .disabled(accountStore.isAccountOperationBlocked)
        }
        .padding(.vertical, 8)
    }

    private var accountSummary: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 3) {
                Image(systemName: "apple.logo")
                Text("Apple")
                Text("でログイン済み")
                    .font(.caption)
                    .foregroundStyle(.green)
            }

            Text("クレジット残高")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(accountStore.accountCredits.formatted())
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(accountStore.accountCredits)))
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .animation(.smooth(duration: 1.0), value: accountStore.accountCredits)

                Text("クレジット")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Text("AI 解説・追加の質問に利用できます。")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 12)
    }
}
