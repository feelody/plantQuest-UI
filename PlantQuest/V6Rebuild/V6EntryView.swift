import SwiftUI

// Swap this local adapter for account-backed authorization when the server is ready.
// Passwords are never persisted; the separate prototype session stores only an account label.
protocol V6AuthenticationService {
    func authorize(_ request: V6AuthenticationRequest) async throws
}

struct V6AuthenticationRequest {
    enum Flow { case login, register, resetPassword }
    let flow: Flow
    let account: String
    let password: String
}

enum V6AuthenticationError: LocalizedError {
    case missingAccount, missingPassword, unavailableFlow

    var errorDescription: String? {
        switch self {
        case .missingAccount: "请输入账号"
        case .missingPassword: "请输入密码"
        case .unavailableFlow: "账号服务尚未接入，注册与找回密码暂不可用。"
        }
    }
}

struct V6LocalAuthenticationService: V6AuthenticationService {
    func authorize(_ request: V6AuthenticationRequest) async throws {
        guard request.flow == .login else { throw V6AuthenticationError.unavailableFlow }
        guard !request.account.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw V6AuthenticationError.missingAccount
        }
        if request.flow != .resetPassword && request.password.isEmpty {
            throw V6AuthenticationError.missingPassword
        }
    }
}

struct V6EntryView: View {
    let signedInAccount: String?
    let onFormal: (String) -> Void
    let onDemo: (V6ExperienceMode) -> Void

    @EnvironmentObject private var cloud: V6CloudAccount
    @State private var authFlow: V6CloudAuthSheet.Flow?
    @State private var account = ""
    @State private var password = ""
    @State private var errorMessage: String?
    @State private var isWorking = false
    @State private var loginTask: Task<Void,Never>?
    @State private var choosingDemo = false
    @State private var showsSoundSettings = false
    @FocusState private var focusedField: V6AuthField?
    @ScaledMetric(relativeTo:.title) private var headingSize = 30.0

    var body: some View {
        NavigationStack { page.toolbar(.hidden,for:.navigationBar) }
    }
    private var page: some View {
        GeometryReader { viewport in
            VStack(spacing:0) {
                entryHeader(compact:viewport.size.width < 600)
                GeometryReader { contentViewport in
                    ScrollView {
                        entryLayout(compact:viewport.size.width < 600)
                            .frame(minHeight:contentViewport.size.height,alignment:.center)
                    }.scrollBounceBehavior(.basedOnSize)
                        .scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively)
                }
            }
        }.foregroundStyle(V6ProfileStyle.ink).background {
            V6AuthBackdrop()
            Color.clear.contentShape(Rectangle()).onTapGesture { V6AuthKeyboard.dismiss() }
        }
            .modifier(V6AuthKeyboardControls(fields:[.email,.password],focus:$focusedField,disabled:isWorking))
            .task { await cloud.loadCapabilities() }
            .onDisappear { loginTask?.cancel();password = "" }
            .fullScreenCover(isPresented:Binding(get:{ authFlow != nil },set:{ if !$0 { authFlow = nil } })) {
                V6CloudAuthSheet(flow:authFlow ?? .register,initialEmail:account,
                                 onSignedIn:{ onFormal(cloud.session?.user.email ?? "") })
            }
            .sheet(isPresented:$choosingDemo) {
                V6DemoSelectionView(onSelect:onDemo).presentationDetents([.medium,.large])
            }
            .sheet(isPresented:$showsSoundSettings) { V6SoundSettingsView() }
    }
    private func entryHeader(compact:Bool) -> some View {
        HStack(spacing:10) {
            brand
            Button { showsSoundSettings = true } label: {
                Image(systemName:"speaker.wave.2").font(.body)
                    .frame(width:44,height:44).contentShape(Rectangle())
            }.accessibilityLabel("音效设置").buttonStyle(V6PressFeedbackStyle())
            if compact {
                V6CurrentCompanion(pose: .camera)
                    .frame(width:76,height:84).accessibilityHidden(true)
            }
        }.frame(maxWidth:480).padding(.horizontal,24).padding(.vertical,compact ? 12 : 18)
            .frame(maxWidth:.infinity)
    }
    private func entryLayout(compact:Bool) -> some View {
        VStack(spacing:compact ? 14 : 22) {
            loginHeading
            loginCard(compact:compact)
            experienceEntrances(compact:compact)
            Label("我们重视并保护你的个人信息",systemImage:"lock.shield")
                .font(.caption).foregroundStyle(V6ProfileStyle.muted).multilineTextAlignment(.center)
        }.frame(maxWidth:480).padding(.horizontal,24).padding(.vertical,compact ? 12 : 18)
            .frame(maxWidth:.infinity)
    }
    private var brand: some View {
        HStack(spacing:10) {
            Image("PlantQuestLogoMark").resizable().scaledToFit().frame(width:42,height:42).accessibilityHidden(true)
            VStack(alignment:.leading,spacing:3) {
                Text("探植记").font(.system(size:23,weight:.bold,design:.rounded))
                Text("发现一株植物，种下一座花园").font(.caption.weight(.medium))
            }
            Spacer(minLength:0)
        }
    }
    private var loginHeading: some View {
        VStack(alignment:.leading,spacing:8) {
            Text(signedInAccount == nil ? "欢迎回到花园" : "继续使用探植记")
                .font(.system(size:headingSize,weight:.bold,design:.rounded))
                .accessibilityAddTraits(.isHeader)
            Text("登录后，发现和进度会自动保存。")
                .font(.subheadline).foregroundStyle(V6ProfileStyle.muted)
        }.frame(maxWidth:.infinity,alignment:.leading).padding(.vertical,8)
    }
    private func loginCard(compact:Bool) -> some View {
        VStack(alignment:.leading,spacing:compact ? 12 : 20) {
            if let signedInAccount {
                Label(signedInAccount,systemImage:"person.crop.circle")
                    .font(.subheadline).padding(16).frame(maxWidth:.infinity,alignment:.leading)
                    .background(.white,in:RoundedRectangle(cornerRadius:17))
            } else {
                VStack(alignment:.leading,spacing:9) {
                    if !compact { Text("邮箱").font(.subheadline.weight(.semibold)) }
                    V6AuthEmailField(email:$account,isLogin:true,focus:$focusedField).submitLabel(.next).onSubmit { focusedField = .password }
                }
                VStack(alignment:.leading,spacing:9) {
                    if !compact { HStack {
                        Text("密码").font(.subheadline.weight(.semibold))
                        Spacer()
                        Button("忘记密码？") { authFlow = .reset }
                            .font(.caption.weight(.semibold)).frame(minHeight:30)
                    }
                    }
                    V6AuthPasswordField(password:$password,focus:$focusedField).submitLabel(.go).onSubmit(submit)
                }
            }
            if let errorMessage {
                Label(errorMessage,systemImage:"exclamationmark.circle").font(.footnote)
                    .foregroundStyle(V6ProfileStyle.coral).fixedSize(horizontal:false,vertical:true)
                    .accessibilityAddTraits(.updatesFrequently)
            }
            V6AuthPrimaryButton(title:signedInAccount == nil ? "登录" : "进入花园",busy:isWorking,
                                disabled:signedInAccount == nil && (account.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || password.isEmpty),action:submit)
            if signedInAccount == nil {
                HStack(spacing:4) {
                    if !compact { Text("第一次来？").foregroundStyle(V6ProfileStyle.muted) }
                    Button(compact ? "创建账号" : "创建你的账号") { authFlow = .register }
                        .fontWeight(.bold).frame(minHeight:44)
                    if compact {
                        Spacer()
                        Button("忘记密码？") { authFlow = .reset }.frame(minHeight:44)
                    }
                }.font(compact ? .footnote : .subheadline).frame(maxWidth:.infinity)
            }
        }.padding(compact ? 20 : 24).background {
            RoundedRectangle(cornerRadius:28).fill(V6ProfileStyle.paper.opacity(0.98))
                .onTapGesture { V6AuthKeyboard.dismiss() }
        }
            .overlay { RoundedRectangle(cornerRadius:28).stroke(V6ProfileStyle.line.opacity(0.8)) }
            .onChange(of:account) { _,_ in errorMessage = nil }
            .onChange(of:password) { _,_ in errorMessage = nil }
    }
    @ViewBuilder private func experienceEntrances(compact:Bool) -> some View {
        if compact {
            HStack(spacing:10) {
                Button { focusedField = nil;password = "";onDemo(.competition) } label: {
                    Label("比赛演示",systemImage:"sparkles").font(.subheadline.bold())
                        .frame(maxWidth:.infinity,minHeight:48)
                        .background(V6ProfileStyle.mint,in:RoundedRectangle(cornerRadius:17))
                }.accessibilityIdentifier("competition-entry")
                Button { focusedField = nil;password = "";choosingDemo = true } label: {
                    Label("演示花园",systemImage:"map").font(.subheadline.weight(.medium))
                        .frame(maxWidth:.infinity,minHeight:48)
                        .background(V6ProfileStyle.paper,in:RoundedRectangle(cornerRadius:17))
                        .overlay { RoundedRectangle(cornerRadius:17).stroke(V6ProfileStyle.line) }
                }
            }.buttonStyle(V6PressFeedbackStyle()).disabled(isWorking)
        } else { VStack(spacing:12) {
            HStack(spacing:12) {
                Rectangle().fill(V6ProfileStyle.line).frame(height:1)
                Text("也可以先逛逛").font(.caption).foregroundStyle(V6ProfileStyle.muted).fixedSize()
                Rectangle().fill(V6ProfileStyle.line).frame(height:1)
            }.padding(.bottom,2)
            Button {
                focusedField = nil;password = "";onDemo(.competition)
            } label: {
                HStack(spacing:12) {
                    Image(systemName:"sparkles").frame(width:22)
                    VStack(alignment:.leading,spacing:3) {
                        Text("比赛演示").font(.subheadline.bold())
                        Text("完整正式流程 · 流光加速 · 仅本机保存").font(.caption)
                    }
                    Spacer()
                    Image(systemName:"arrow.right").font(.subheadline.weight(.semibold))
                }.padding(16).background(V6ProfileStyle.mint,in:RoundedRectangle(cornerRadius:20))
            }.accessibilityIdentifier("competition-entry")
            Button {
                focusedField = nil;password = "";choosingDemo = true
            } label: {
                HStack(spacing:8) {
                    Image(systemName:"map")
                    Text("参观演示花园")
                    Image(systemName:"arrow.up.right").font(.caption.weight(.semibold))
                }.font(.subheadline.weight(.medium)).frame(maxWidth:.infinity,minHeight:44)
            }
        }.buttonStyle(V6PressFeedbackStyle()).disabled(isWorking)
        }
    }
    private func submit() {
        guard !isWorking else { return }
        V6AuthKeyboard.dismiss()
        if let signedInAccount { onFormal(signedInAccount);return }
        focusedField = nil;isWorking = true;errorMessage = nil
        let email = account.trimmingCharacters(in:.whitespacesAndNewlines)
        loginTask = Task { @MainActor in
            defer { isWorking = false }
            do {
                try await cloud.login(email:email,password:password)
                try Task.checkCancellation();account = "";password = "";onFormal(email)
            } catch is CancellationError { }
            catch V6CloudError.emailUnverified { password = "";authFlow = .verify }
            catch V6CloudError.expired { errorMessage = "邮箱或密码不正确，再检查一下吧。" }
            catch { errorMessage = error.localizedDescription }
        }
    }
}
