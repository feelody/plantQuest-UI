import SwiftUI
import UIKit

enum V6AuthField: Hashable {
    case email, password, confirmationPassword, code, name, consentPassword, deletionPassword, clearPassword
}

enum V6AuthKeyboard {
    static func dismiss() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),to:nil,from:nil,for:nil)
    }
}

/// Let iOS host the accessory bar; only its actions and field order are ours.
struct V6AuthKeyboardControls: ViewModifier {
    let fields: [V6AuthField]
    let focus: FocusState<V6AuthField?>.Binding
    var disabled = false
    @State private var softwareKeyboardVisible = false
    private var index: Int? { focus.wrappedValue.flatMap { fields.firstIndex(of:$0) } }

    func body(content:Content) -> some View {
        content
            .toolbar {
                ToolbarItemGroup(placement:.keyboard) {
                    if softwareKeyboardVisible && focus.wrappedValue != nil {
                        navigationButton("chevron.up",title:"上一项",delta:-1)
                        navigationButton("chevron.down",title:"下一项",delta:1)
                        Spacer()
                        Button("完成",systemImage:"checkmark") { focus.wrappedValue = nil }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.automatic)
                            .tint(.primary)
                            .accessibilityHint("收起键盘")
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for:UIResponder.keyboardWillChangeFrameNotification)) { notification in
                updateVisibility(notification)
            }
            .onReceive(NotificationCenter.default.publisher(for:UIResponder.keyboardWillHideNotification)) { _ in
                softwareKeyboardVisible = false
            }
            .onDisappear { softwareKeyboardVisible = false }
    }

    private func navigationButton(_ symbol:String,title:String,delta:Int) -> some View {
        let enabled = !disabled && index.map { fields.indices.contains($0 + delta) } == true
        return Button { move(delta) } label: {
            Image(systemName:symbol)
        }
        .buttonStyle(.automatic)
        .tint(.primary)
        .accessibilityLabel(title)
        .disabled(!enabled)
    }

    private func updateVisibility(_ notification:Notification) {
        guard notification.userInfo?[UIResponder.keyboardIsLocalUserInfoKey] as? Bool != false,
              let frame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect,
              let window = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
                .filter({ $0.activationState == .foregroundActive }).flatMap(\.windows).first(where:\.isKeyWindow) else {
            softwareKeyboardVisible = false;return
        }
        let inWindow = window.convert(frame,from:window.screen.coordinateSpace)
        // Hardware keyboards can report a small accessory-only frame. It must
        // not leave a floating toolbar over the login card after typing ends.
        softwareKeyboardVisible = inWindow.intersection(window.bounds).height > 100
    }
    private func move(_ delta:Int) {
        guard let index, fields.indices.contains(index + delta), !disabled else { return }
        focus.wrappedValue = fields[index + delta]
    }
}

/// Shared account surfaces use the garden's own palette and illustration assets.
struct V6AuthBackdrop: View {
    var body: some View {
        GeometryReader { viewport in
            V6GardenBackdrop()
                .frame(width:viewport.size.width,height:viewport.size.height).clipped()
                .overlay {
                    LinearGradient(stops:[
                        .init(color:V6ProfileStyle.paper.opacity(0.24),location:0),
                        .init(color:V6ProfileStyle.paper.opacity(0.88),location:0.36),
                        .init(color:V6ProfileStyle.paper,location:0.72)
                    ],startPoint:.top,endPoint:.bottom)
                }
        }.ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct V6AuthInput<Content: View>: View {
    let symbol: String
    @ViewBuilder let content: Content
    var body: some View {
        HStack(spacing:12) {
            Image(systemName:symbol).font(.body.weight(.medium))
                .foregroundStyle(V6ProfileStyle.teal).frame(width:22).accessibilityHidden(true)
            content.font(.body).foregroundStyle(V6ProfileStyle.ink).tint(V6ProfileStyle.teal)
        }.padding(.horizontal,16).frame(minHeight:56)
            .background(.white,in:RoundedRectangle(cornerRadius:17))
            .overlay { RoundedRectangle(cornerRadius:17).stroke(V6ProfileStyle.line,lineWidth:1) }
    }
}

struct V6AuthPasswordField: View {
    @Binding var password: String
    var isNewPassword = false
    var prompt = "输入密码"
    var accessibilityTitle: String?
    var focus: FocusState<V6AuthField?>.Binding?
    var field: V6AuthField = .password
    @FocusState private var internalFocus: V6AuthField?
    @State private var visible = false
    var body: some View {
        V6AuthInput(symbol:"lock") {
            Group {
                if visible {
                    TextField("密码",text:$password,prompt:Text(prompt).foregroundStyle(.gray))
                        .autocorrectionDisabled().textInputAutocapitalization(.never)
                } else { SecureField("密码",text:$password,prompt:Text(prompt).foregroundStyle(.gray)) }
            }.textContentType(isNewPassword ? .newPassword : .password)
                .focused(focus ?? $internalFocus,equals:field)
                .accessibilityLabel(accessibilityTitle ?? (isNewPassword ? "设置密码" : "密码"))
            Button {
                let wasFocused = (focus ?? $internalFocus).wrappedValue == field
                visible.toggle()
                if wasFocused { (focus ?? $internalFocus).wrappedValue = field }
            } label: {
                Image(systemName:visible ? "eye.slash" : "eye").font(.body)
                    .frame(width:44,height:44).contentShape(Rectangle())
            }.foregroundStyle(V6ProfileStyle.muted).buttonStyle(V6FullAreaButtonStyle())
                .accessibilityLabel(visible ? "隐藏密码" : "显示密码")
        }
    }
}

struct V6AuthEmailField: View {
    @Binding var email: String
    var isLogin = false
    var focus: FocusState<V6AuthField?>.Binding?
    @FocusState private var internallyFocused: V6AuthField?
    var body: some View {
        V6AuthInput(symbol:"envelope") {
            TextField("邮箱",text:$email,prompt:Text("输入邮箱").foregroundStyle(.gray))
                .textContentType(isLogin ? .username : .emailAddress).keyboardType(.emailAddress)
                .textInputAutocapitalization(.never).autocorrectionDisabled().accessibilityLabel("邮箱")
                .focused(focus ?? $internallyFocused,equals:.email)
        }
    }
}

struct V6PrivacyPolicyButton: View {
    let title: String
    var kind: V6PrivacyKind = .general
    @State private var showingPolicy = false
    var body: some View {
        Button(title) { showingPolicy = true }
            .frame(minHeight:44)
            .sheet(isPresented:$showingPolicy) {
                V6PrivacyPolicySheet(kind:kind).presentationDetents([.large])
            }
    }
}

private struct V6PrivacyPolicySheet: View {
    @EnvironmentObject private var account: V6CloudAccount
    @Environment(\.dismiss) private var dismiss
    let kind: V6PrivacyKind
    @State private var document: V6CloudPrivacyDocument?
    @State private var failure: String?
    @State private var retry = 0
    var body: some View {
        NavigationStack {
            Group {
                if let document {
                    ScrollView {
                        VStack(alignment:.leading,spacing:24) {
                            VStack(alignment:.leading,spacing:8) {
                                Text("探植记 · 个人信息保护").font(.caption.bold()).foregroundStyle(V6ProfileStyle.teal)
                                Text(document.title).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                                Text("授权版本：\(document.version)\n文本修订：\(document.revisionDate)")
                                    .font(.caption).foregroundStyle(V6ProfileStyle.muted)
                            }
                            Text(verbatim:document.introduction).font(.body)
                            ForEach(document.sections.indices,id:\.self) { index in
                                let section = document.sections[index]
                                VStack(alignment:.leading,spacing:12) {
                                    Text(verbatim:section.heading).font(.headline).accessibilityAddTraits(.isHeader)
                                    ForEach(section.paragraphs.indices,id:\.self) { paragraph in
                                        Text(verbatim:section.paragraphs[paragraph]).font(.subheadline).lineSpacing(5)
                                    }
                                }
                            }
                        }.textSelection(.enabled).frame(maxWidth:600,alignment:.leading)
                            .padding(24).frame(maxWidth:.infinity)
                    }.scrollBounceBehavior(.basedOnSize)
                } else if let failure {
                    VStack(spacing:18) {
                        Image(systemName:"wifi.exclamationmark").font(.largeTitle)
                        Text("暂时无法读取政策").font(.headline)
                        Text(failure).font(.subheadline).multilineTextAlignment(.center)
                        Button("重新加载") { retry += 1 }.frame(minHeight:44)
                    }.padding(24)
                } else { ProgressView("正在读取…") }
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
                .foregroundStyle(V6ProfileStyle.ink).background(V6ProfileStyle.paper)
                .navigationTitle(kind.title).navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement:.confirmationAction) { Button("完成") { dismiss() } } }
        }.tint(V6ProfileStyle.teal)
            .task(id:retry) {
                failure = nil
                do { document = try await account.privacyDocument(kind) }
                catch is CancellationError { }
                catch { if !Task.isCancelled { failure = error.localizedDescription } }
            }
    }
}

struct V6AuthPrimaryButton: View {
    let title: String
    var busy = false
    var disabled = false
    let action: () -> Void
    var body: some View {
        Button(action:action) {
            HStack(spacing:10) {
                if busy { ProgressView().tint(.white) }
                Text(title).font(.headline).multilineTextAlignment(.center)
                    .fixedSize(horizontal:false,vertical:true)
                if !busy { Image(systemName:"arrow.right").font(.subheadline.weight(.semibold)) }
            }.padding(.horizontal,18).padding(.vertical,12)
                .frame(maxWidth:.infinity,minHeight:54).contentShape(Capsule())
        }.foregroundStyle(.white).background(V6ProfileStyle.ink,in:Capsule())
            .opacity(disabled && !busy ? 0.45 : 1)
            .buttonStyle(V6PressFeedbackStyle()).disabled(disabled || busy)
    }
}

struct V6CloudAuthSheet: View {
    enum Flow { case register, reset, verify }
    private enum Stage: Hashable { case account, guardian, verification, resetSuccess }
    @EnvironmentObject private var account: V6CloudAccount
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.v6BackSwipeEnabled) private var parentSwipeEnabled
    let flow: Flow
    var initialEmail = ""
    let onSignedIn: () -> Void
    @FocusState private var focusedField: V6AuthField?
    @State private var email = ""
    @State private var password = ""
    @State private var confirmationPassword = ""
    @State private var code = ""
    @State private var ageBand = ""
    @State private var agreed = false
    @State private var guardianConfirmed = false
    @State private var showsGuardianConfirmation = false
    @State private var guardianAgreed = false
    @State private var challenge: UUID?
    @State private var busy = false
    @State private var message: String?
    @State private var failure: String?
    @State private var didReset = false
    @State private var resendAfter: Date = .distantPast
    @State private var actionTask: Task<Void,Never>?
    @State private var movingForward = true
    @ScaledMetric(relativeTo:.title) private var headingSize = 29.0
    private var isVerification: Bool { challenge != nil }
    private var needsGuardian: Bool { flow == .register && !isVerification && ageBand == "under14" && !guardianConfirmed }
    private var stage: Stage {
        showsGuardianConfirmation ? .guardian : didReset ? .resetSuccess : isVerification ? .verification : .account
    }
    private var stepAnimation: Animation? { reduceMotion ? nil : V6Motion.controls(reduceMotion:false) }
    private var stepTransition: AnyTransition {
        V6Motion.pageTransition(forward:movingForward,reduceMotion:reduceMotion)
            .combined(with:.opacity)
    }
    private var title: String { flow == .reset ? "找回密码" : "创建账号" }
    private var emailReady: Bool {
        let value = email.trimmingCharacters(in:.whitespacesAndNewlines)
        return value.contains("@") && value.split(separator:"@").last?.contains(".") == true
    }
    private var passwordReady: Bool { password.count >= 10 && password.count <= 128 && password.contains(where:{$0.isLetter}) && password.contains(where:{$0.isNumber}) }
    private var passwordsMatch: Bool { !confirmationPassword.isEmpty && confirmationPassword == password }
    private var registrationReady: Bool {
        agreed && passwordsMatch && !ageBand.isEmpty && (ageBand != "under14" || guardianConfirmed)
    }

    var body: some View {
        NavigationStack { page.toolbar(.hidden,for:.navigationBar) }
    }
    private var page: some View {
        VStack(spacing:0) {
            V6PageHeader(title:showsGuardianConfirmation ? "家长确认" : isVerification || flow == .verify ? "确认邮箱" : title,onBack:back)
            GeometryReader { viewport in
                ZStack {
                    if showsGuardianConfirmation {
                        guardianConfirmation
                            .frame(maxWidth:480,maxHeight:.infinity)
                            .padding(.horizontal,24).padding(.top,14).padding(.bottom,16)
                            .frame(maxWidth:.infinity,maxHeight:.infinity)
                            .transition(stepTransition)
                    } else {
                        ScrollView {
                            formContent.frame(minHeight:viewport.size.height,alignment:.center)
                        }.scrollBounceBehavior(.basedOnSize)
                            .scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively)
                            .id(stage).transition(stepTransition)
                    }
                }.frame(width:viewport.size.width,height:viewport.size.height).clipped()
                    .animation(stepAnimation,value:stage)
            }
        }.foregroundStyle(V6ProfileStyle.ink).background {
            V6AuthBackdrop()
            Color.clear.contentShape(Rectangle()).onTapGesture { V6AuthKeyboard.dismiss() }
        }
            .modifier(V6AuthKeyboardControls(fields:keyboardFields,focus:$focusedField,disabled:busy))
            .onAppear { email = initialEmail }
            .onChange(of:stage) { _,_ in focusedField = nil }
            .onDisappear { actionTask?.cancel();password = "";confirmationPassword = "";code = "" }
            .interactiveDismissDisabled(busy)
            .v6SwipeBack(enabled:!busy,prefersNativePop:false,action:back)
            .v6BackSwipeSurface(resetOn:stage)
            .environment(\.v6BackSwipeEnabled,parentSwipeEnabled && !busy)
    }

    private var keyboardFields: [V6AuthField] {
        if showsGuardianConfirmation || didReset { return [] }
        if isVerification { return flow == .register ? [.code] : [.code,.password] }
        if flow == .register {
            return registrationAccountVisible ? [.email,.password,.confirmationPassword] : []
        }
        return [.email]
    }
    private var registrationAccountVisible: Bool {
        !ageBand.isEmpty && (ageBand != "under14" || guardianConfirmed)
    }
    private func advanceInput() {
        guard let field = focusedField, let i = keyboardFields.firstIndex(of:field) else { return }
        focusedField = keyboardFields.indices.contains(i+1) ? keyboardFields[i+1] : nil
    }

    private var formContent: some View {
        VStack(alignment:.leading,spacing:24) {
            hero
            VStack(alignment:.leading,spacing:22) {
                if didReset { resetSuccess }
                else {
                    progress
                    if isVerification { verificationFields.disabled(busy) }
                    else { accountFields.disabled(busy) }
                    if let failure { feedback(failure,symbol:"exclamationmark.circle",isError:true) }
                    if let message { feedback(message,symbol:"envelope",isError:false) }
                    if flow == .register && ageBand.isEmpty {
                        Text("先选择你的年龄段，再继续。").font(.footnote).foregroundStyle(V6ProfileStyle.muted)
                    }
                    V6AuthPrimaryButton(title:buttonTitle,busy:busy,disabled:!canSubmit,action:submit)
                        .accessibilityHint(needsGuardian ? "进入家长确认页，确认后填写邮箱与密码" : "")
                    if isVerification { resendButton }
                }
            }.padding(24)
                .background {
                    RoundedRectangle(cornerRadius:28).fill(V6ProfileStyle.paper.opacity(0.98))
                        .onTapGesture { focusedField = nil }
                }
                .overlay { RoundedRectangle(cornerRadius:28).stroke(V6ProfileStyle.line.opacity(0.8)) }
            Label("你的个人信息仅用于账号服务与进度同步",systemImage:"lock.shield")
                .font(.caption).foregroundStyle(V6ProfileStyle.muted)
                .frame(maxWidth:.infinity).multilineTextAlignment(.center)
        }.frame(maxWidth:480).padding(.horizontal,24).padding(.vertical,16)
            .frame(maxWidth:.infinity)
    }

    private var hero: some View {
        HStack(alignment:.center,spacing:12) {
            VStack(alignment:.leading,spacing:10) {
                Text(flow == .reset ? "把花园找回来" : isVerification || flow == .verify ? "一封信，\n就能与你相认" : "种下你的\n第一份好奇")
                    .font(.system(size:headingSize,weight:.bold,design:.rounded)).fixedSize(horizontal:false,vertical:true)
                Text(flow == .reset ? "放心，你的发现和进度都还在。" : "让每一次相遇，都留在你的花园里。")
                    .font(.subheadline).foregroundStyle(V6ProfileStyle.muted).fixedSize(horizontal:false,vertical:true)
            }.frame(maxWidth:.infinity,alignment:.leading)
            V6CurrentCompanion(pose: .camera)
                .frame(width:104,height:112).accessibilityHidden(true)
        }.padding(.horizontal,4).padding(.vertical,8)
    }

    private var progress: some View {
        HStack(spacing:10) {
            stepLabel(1,flow == .reset ? "找回账号" : "填写账号",active:!isVerification)
            Capsule().fill(V6ProfileStyle.line).frame(width:24,height:2).accessibilityHidden(true)
            stepLabel(2,flow == .reset ? "设置新密码" : "确认邮箱",active:isVerification)
            Spacer(minLength:0)
        }.accessibilityElement(children:.combine)
    }
    private func stepLabel(_ number:Int,_ text:String,active:Bool) -> some View {
        HStack(spacing:6) {
            Text(String(number)).font(.caption.bold()).frame(width:24,height:24)
                .background(active ? V6ProfileStyle.ink : V6ProfileStyle.mint,in:Circle())
                .foregroundStyle(active ? .white : V6ProfileStyle.muted)
            Text(text).font(.caption.weight(active ? .bold : .medium))
                .foregroundStyle(active ? V6ProfileStyle.ink : V6ProfileStyle.muted)
        }
    }
    private var accountFields: some View {
        VStack(alignment:.leading,spacing:18) {
            if flow == .verify {
                Text("还差一步，确认这是你的邮箱").font(.headline)
                Text("输入注册时的邮箱，我们会重新寄出验证码。")
                    .font(.subheadline).foregroundStyle(V6ProfileStyle.muted)
            }
            if flow == .register {
                ageChoices
                if ageBand == "under14" { guardianFields }
            }
            if flow != .register || !ageBand.isEmpty && (ageBand != "under14" || guardianConfirmed) {
            labeled("邮箱") { V6AuthEmailField(email:$email,focus:$focusedField).submitLabel(flow == .register ? .next : .done).onSubmit(advanceInput) }
            if flow == .register {
                labeled("密码") { V6AuthPasswordField(password:$password,isNewPassword:true,focus:$focusedField).submitLabel(isVerification ? .done : .next).onSubmit(advanceInput) }
                Text("10—128 位，包含字母和数字").font(.caption).foregroundStyle(V6ProfileStyle.muted).padding(.top,-10)
                labeled("确认密码") {
                    V6AuthPasswordField(password:$confirmationPassword,isNewPassword:true,prompt:"再次输入密码",accessibilityTitle:"确认密码",focus:$focusedField,field:.confirmationPassword).submitLabel(.done).onSubmit(advanceInput)
                }
                if !confirmationPassword.isEmpty && !passwordsMatch {
                    feedback("两次输入的密码不一致",symbol:"exclamationmark.circle",isError:true)
                }
            }
            }
            if flow == .register && !ageBand.isEmpty && (ageBand != "under14" || guardianConfirmed) {
                consent
                if account.isTestRegistration {
                    Label("目前仅向受邀邮箱开放",systemImage:"envelope.badge")
                        .font(.caption).foregroundStyle(V6ProfileStyle.muted)
                }
            }
        }
    }
    private var ageChoices: some View {
        VStack(alignment:.leading,spacing:10) {
            Text("你的年龄段").font(.subheadline.weight(.semibold))
            HStack(spacing:10) {
                ageChoice("不满 14 岁",value:"under14")
                ageChoice("已满 14 岁",value:"14plus")
            }
        }
    }
    private func ageChoice(_ text:String,value:String) -> some View {
        Button {
            // The transaction must include the centering parent and hero, not
            // only the card whose changing height moves all its siblings.
            withAnimation(stepAnimation) {
                if ageBand != value { guardianConfirmed = false;guardianAgreed = false;agreed = false;email = "";password = "";confirmationPassword = "" }
                ageBand = value;failure = nil
            }
        } label: {
            HStack(spacing:7) {
                Image(systemName:ageBand == value ? "checkmark.circle.fill" : "circle")
                Text(text).font(.subheadline.weight(.medium))
            }.frame(maxWidth:.infinity,minHeight:48)
                .background(ageBand == value ? V6ProfileStyle.mint : .white,in:RoundedRectangle(cornerRadius:15))
                .overlay { RoundedRectangle(cornerRadius:15).stroke(ageBand == value ? V6ProfileStyle.teal : V6ProfileStyle.line) }
        }.buttonStyle(V6PressFeedbackStyle()).accessibilityAddTraits(ageBand == value ? .isSelected : [])
    }
    private var guardianFields: some View {
        VStack(alignment:.leading,spacing:10) {
            Label(guardianConfirmed ? "家长已确认" : "请家长一起开启花园",systemImage:guardianConfirmed ? "checkmark.shield" : "person.2")
                .font(.subheadline.bold())
            Text(guardianConfirmed ? "接下来填写邮箱与密码，验证邮箱后即可开启花园。" : "下一步请家长阅读并确认儿童隐私事项，再填写注册邮箱。")
                .font(.caption).foregroundStyle(V6ProfileStyle.muted)
            if guardianConfirmed {
                Button("重新查看并确认",action:openGuardian)
                    .font(.subheadline.bold()).frame(minHeight:44).buttonStyle(V6PressFeedbackStyle())
            }
        }.padding(16).background(V6ProfileStyle.mint.opacity(0.7),in:RoundedRectangle(cornerRadius:20))
    }
    private var guardianConfirmation: some View {
        VStack(alignment:.leading,spacing:16) {
            Label("陪孩子一起，安心探索",systemImage:"leaf.circle").font(.title2.bold())
                .fixedSize(horizontal:false,vertical:true).accessibilityAddTraits(.isHeader)
            Text("请将设备交给家长或其他监护人，阅读后自主决定是否开启云端账号。")
                .font(.footnote).foregroundStyle(V6ProfileStyle.muted).fixedSize(horizontal:false,vertical:true)
            ScrollView {
                VStack(alignment:.leading,spacing:18) {
                    guardianNotice("保存哪些信息",text:"注册邮箱、密码哈希、昵称、预设头像、市级城市，以及花园、积分、库存、植物档案、任务进度和观察文字。不要求儿童姓名、生日、学校或精确位置。")
                    guardianNotice("用于什么",text:"提供登录、找回密码和跨设备自动同步。验证码邮件由 Resend 投递，需向其提供注册邮箱及验证码。")
                    guardianNotice("保存与删除",text:"资料保存在中国境内阿里云服务器，账号使用期间保存。撤回或注销后删除主要云端资料，加密备份七天内轮换；恢复备份时继续执行删除记录。")
                    guardianNotice("由你决定",text:"暂不开启不会创建云端账号。注册完成后，在“账号与隐私”可查看授权、撤回并删除云端资料。")
                    V6PrivacyPolicyButton(title:"阅读《儿童隐私保护指引》",kind:.children)
                        .font(.subheadline.bold()).frame(minHeight:44)
                    Text("指引版本：\(account.childPolicyVersion)").font(.caption).foregroundStyle(V6ProfileStyle.muted)
                }.frame(maxWidth:.infinity,alignment:.leading).padding(16)
            }.scrollBounceBehavior(.basedOnSize)
                .frame(maxWidth:.infinity,maxHeight:.infinity)
                .background(.white.opacity(0.65),in:RoundedRectangle(cornerRadius:16))
                .overlay { RoundedRectangle(cornerRadius:16).stroke(V6ProfileStyle.line) }
            VStack(spacing:10) {
                Button { guardianAgreed.toggle() } label: {
                    HStack(alignment:.top,spacing:10) {
                        Image(systemName:guardianAgreed ? "checkmark.square.fill" : "square").font(.title3)
                        Text("我是孩子的监护人，已阅读并同意上述儿童个人信息处理事项。")
                            .font(.subheadline).multilineTextAlignment(.leading)
                    }.frame(maxWidth:.infinity,minHeight:48,alignment:.leading).contentShape(Rectangle())
                }.buttonStyle(V6FullAreaButtonStyle()).accessibilityValue(guardianAgreed ? "已勾选" : "未勾选")
                V6AuthPrimaryButton(title:"同意并继续注册",disabled:!guardianAgreed) {
                    movingForward = false
                    guardianConfirmed = true;showsGuardianConfirmation = false
                }
                Button("暂不开启") { email = "";password = "";guardianAgreed = false;guardianConfirmed = false;dismiss() }
                    .font(.subheadline.weight(.semibold)).frame(maxWidth:.infinity,minHeight:44)
            }.fixedSize(horizontal:false,vertical:true).layoutPriority(1)
        }.padding(20)
            .background(V6ProfileStyle.paper.opacity(0.98),in:RoundedRectangle(cornerRadius:28))
            .overlay { RoundedRectangle(cornerRadius:28).stroke(V6ProfileStyle.line.opacity(0.8)) }
    }
    private func guardianNotice(_ title:String,text:String) -> some View {
        VStack(alignment:.leading,spacing:6) {
            Text(title).font(.subheadline.bold())
            Text(text).font(.footnote).foregroundStyle(V6ProfileStyle.muted).fixedSize(horizontal:false,vertical:true)
        }
    }
    private var consent: some View {
        HStack(alignment:.top,spacing:9) {
            Button { agreed.toggle() } label: {
                Image(systemName:agreed ? "checkmark.square.fill" : "square")
                    .font(.title3).frame(width:44,height:44).contentShape(Rectangle())
            }.buttonStyle(V6FullAreaButtonStyle()).accessibilityLabel("同意隐私政策")
                .accessibilityValue(agreed ? "已勾选" : "未勾选")
            HStack(spacing:0) {
                Text("我已阅读并同意 ").foregroundStyle(V6ProfileStyle.muted)
                V6PrivacyPolicyButton(title:"《隐私政策》").fontWeight(.semibold)
            }.font(.caption).frame(minHeight:44).tint(V6ProfileStyle.teal)
        }
    }
    private var verificationFields: some View {
        VStack(alignment:.leading,spacing:18) {
            Label("邮件正在等你",systemImage:"envelope.open").font(.headline)
            Text(email).font(.subheadline.weight(.semibold)).textSelection(.enabled)
            Text("把邮件中的 6 位验证码填在这里，10 分钟内有效。")
                .font(.subheadline).foregroundStyle(V6ProfileStyle.muted)
            V6AuthInput(symbol:"number") {
                TextField("6 位验证码",text:$code).textContentType(.oneTimeCode).keyboardType(.numberPad).focused($focusedField,equals:.code)
                    .font(.system(size:25,weight:.semibold,design:.monospaced)).tracking(6).accessibilityLabel("邮件验证码")
                    .onChange(of:code) { _, value in code = String(value.filter { $0.isASCII && $0.isNumber }.prefix(6)) }
            }
            if flow != .register {
                labeled(flow == .reset ? "新密码" : "设置登录密码") { V6AuthPasswordField(password:$password,isNewPassword:true,focus:$focusedField).submitLabel(isVerification ? .done : .next).onSubmit(advanceInput) }
                Text("至少 10 位，包含字母和数字").font(.caption).foregroundStyle(V6ProfileStyle.muted)
            }
            Button("邮箱填错了？返回修改",action:back).font(.caption.weight(.semibold))
                .frame(minHeight:44).disabled(busy)
        }
    }
    private var resendButton: some View {
        TimelineView(.periodic(from:.now,by:1)) { context in
            let seconds = max(0,Int(ceil(resendAfter.timeIntervalSince(context.date))))
            Button(seconds > 0 ? "\(seconds) 秒后可重新发送" : "没有收到？重新发送") {
                run {
                    challenge = try await account.requestCode(email:email,purpose:flow == .reset ? "reset" : "verify").challengeId
                    resendAfter = Date().addingTimeInterval(60)
                    message = "已请求重新发送，请检查收件箱或垃圾邮件。"
                }
            }.font(.subheadline.weight(.semibold)).frame(maxWidth:.infinity,minHeight:44)
                .disabled(busy || seconds > 0)
        }
    }
    private var resetSuccess: some View {
        VStack(alignment:.leading,spacing:18) {
            Image(systemName:"checkmark.seal.fill").font(.system(size:36)).foregroundStyle(V6ProfileStyle.teal)
            Text("密码已更新").font(.title2.bold())
            Text("带上新密码，回到你的花园吧。").foregroundStyle(V6ProfileStyle.muted)
            V6AuthPrimaryButton(title:"返回登录") { dismiss() }
        }
    }
    private var canSubmit: Bool {
        !busy && (needsGuardian || (isVerification ? code.count == 6 && passwordReady && (flow != .register || passwordsMatch) : emailReady && (flow != .register || passwordReady && registrationReady)))
    }
    private var buttonTitle: String {
        needsGuardian ? "下一步：家长确认" : isVerification ? (flow == .reset ? "保存新密码" : "确认并进入花园") : flow == .reset ? "发送重置验证码" : flow == .verify ? "发送验证邮件" : ageBand.isEmpty ? "下一步" : "创建账号并验证邮箱"
    }
    private func openGuardian() {
        movingForward = true
        guardianAgreed = false;guardianConfirmed = false;showsGuardianConfirmation = true;failure = nil
    }
    private func submit() {
        guard canSubmit else { return }
        V6AuthKeyboard.dismiss()
        if needsGuardian { openGuardian();return }
        movingForward = true
        run {
            if let challenge {
                if flow == .reset {
                    try await account.reset(challenge,code:code,password:password)
                    password = "";confirmationPassword = "";code = "";message = nil;didReset = true
                } else {
                    try await account.verify(challenge,code:code,password:password)
                    password = "";confirmationPassword = "";code = "";dismiss();onSignedIn()
                }
            } else {
                email = email.trimmingCharacters(in:.whitespacesAndNewlines)
                if flow == .register {
                    challenge = try await account.register(email:email,password:password,ageBand:ageBand,guardianConfirmed:guardianConfirmed).challengeId
                } else {
                    challenge = try await account.requestCode(email:email,purpose:flow == .reset ? "reset" : "verify").challengeId
                }
                resendAfter = Date().addingTimeInterval(60);code = "";message = nil
            }
        }
    }
    private func back() {
        guard !busy else { return }
        movingForward = false
        if showsGuardianConfirmation { showsGuardianConfirmation = false;guardianAgreed = false }
        else if challenge != nil && !didReset { challenge = nil;code = "";message = nil;failure = nil }
        else { password = "";confirmationPassword = "";dismiss() }
    }
    private func run(_ action:@escaping @MainActor () async throws -> Void) {
        guard !busy else { return };busy = true;failure = nil
        actionTask = Task { @MainActor in
            defer { busy = false }
            do { try await action() }
            catch is CancellationError { }
            catch { failure = error.localizedDescription }
        }
    }
    private func labeled<Content:View>(_ label:String,@ViewBuilder content:() -> Content) -> some View {
        VStack(alignment:.leading,spacing:8) { Text(label).font(.subheadline.weight(.semibold));content() }
    }
    private func feedback(_ text:String,symbol:String,isError:Bool) -> some View {
        Label(text,systemImage:symbol).font(.footnote).fixedSize(horizontal:false,vertical:true)
            .foregroundStyle(isError ? V6ProfileStyle.coral : V6ProfileStyle.teal)
            .accessibilityAddTraits(.updatesFrequently)
    }
}

/// Both the first sign-in and Settings require the same explicit import choice.
/// Dismissing this sheet never assigns local data to an account.
struct V6LegacyGardenImportSheet: View {
    @EnvironmentObject private var account: V6CloudAccount
    @Environment(\.dismiss) private var dismiss
    @State private var busy = false
    @State private var failure: String?

    var body: some View {
        VStack(spacing:0) {
            HStack(spacing:12) {
                Image(systemName:"leaf.fill").font(.title3).foregroundStyle(V6ProfileStyle.teal)
                    .frame(width:44,height:44).background(V6ProfileStyle.mint,in:RoundedRectangle(cornerRadius:15))
                Text("接回原来的花园").font(.title3.bold()).accessibilityAddTraits(.isHeader)
                Spacer(minLength:0)
                Button { dismiss() } label: {
                    Image(systemName:"xmark").font(.subheadline.weight(.semibold)).frame(width:44,height:44)
                        .background(V6ProfileStyle.line.opacity(0.5),in:Circle())
                }.buttonStyle(V6PressFeedbackStyle()).accessibilityLabel("暂不导入").disabled(busy)
            }.padding(.horizontal,24).padding(.top,28).padding(.bottom,16)
            ScrollView {
                VStack(alignment:.leading,spacing:18) {
                    Text("这台设备上有一份登录前的花园进度。你可以将它导入当前账号，继续照料熟悉的植物。")
                        .font(.subheadline).foregroundStyle(V6ProfileStyle.muted)
                    VStack(alignment:.leading,spacing:8) {
                        Label("将导入到这个账号",systemImage:"person.crop.circle").font(.caption.weight(.medium))
                            .foregroundStyle(V6ProfileStyle.muted)
                        Text(account.session?.user.email ?? "").font(.subheadline.weight(.semibold))
                            .textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
                    }.frame(maxWidth:.infinity,alignment:.leading).padding(16)
                        .background(V6ProfileStyle.mint,in:RoundedRectangle(cornerRadius:18))
                    Label("植物与花园进度随账号保存",systemImage:"checkmark.icloud")
                    Label("保留原始存档备份",systemImage:"tray.full")
                    Text("本次导入不上传照片。暂不导入时，也可以稍后在“账号与隐私”中处理。")
                        .font(.footnote).foregroundStyle(V6ProfileStyle.muted)
                    if let failure {
                        Label(failure,systemImage:"exclamationmark.circle").font(.footnote)
                            .foregroundStyle(V6ProfileStyle.coral).accessibilityAddTraits(.updatesFrequently)
                    }
                }.font(.subheadline).frame(maxWidth:.infinity,alignment:.leading)
                    .padding(.horizontal,24).padding(.bottom,20)
            }.scrollBounceBehavior(.basedOnSize)
            VStack(spacing:4) {
                V6AuthPrimaryButton(title:busy ? "正在导入…" : "导入并继续",busy:busy,action:importGarden)
                Button("暂不导入") { dismiss() }.font(.subheadline.weight(.semibold))
                    .frame(maxWidth:.infinity,minHeight:44).buttonStyle(V6PressFeedbackStyle()).disabled(busy)
            }.padding(.horizontal,24).padding(.top,12).padding(.bottom,12)
                .background(V6ProfileStyle.paper)
        }.foregroundStyle(V6ProfileStyle.ink).tint(V6ProfileStyle.teal)
            .background(V6ProfileStyle.paper.ignoresSafeArea())
            .presentationDetents([.medium,.large]).presentationDragIndicator(.visible)
            .presentationCornerRadius(30).presentationBackground(V6ProfileStyle.paper)
            .interactiveDismissDisabled(busy)
            .environment(\.v6NavigationBack,nil)
    }

    private func importGarden() {
        guard !busy else { return }
        busy = true;failure = nil
        Task { @MainActor in
            defer { busy = false }
            do {
                try await account.importLegacy()
                account.synchronize()
                dismiss()
            } catch { failure = error.localizedDescription }
        }
    }
}

struct V6CloudSettingsView: View {
    @EnvironmentObject private var account: V6CloudAccount
    @EnvironmentObject private var store: V6ExperienceStore
    let onSignOut: () -> Void
    @FocusState private var focusedField: V6AuthField?
    @State private var showsClearData = false
    @State private var clearPassword = ""
    @State private var showsClearDetails = false
    @State private var showsDeletionDetails = false
    @State private var showsConsentDetails = false
    @State private var manuallySyncing = false
    @State private var manualSyncResult: String?
    @State private var manualSyncFailed = false
    @State private var syncTask: Task<Void,Never>?
    @State private var completionMessage: String?
    @State private var name = ""
    @State private var city = ""
    @State private var busy = false
    @State private var failure: String?
    @State private var password = ""
    @State private var showsDeletion = false
    @State private var withdrawingChildConsent = false
    @State private var consentPassword = ""
    @State private var authFlow: V6CloudAuthSheet.Flow?
    @State private var showsCloudReplacement = false
    @State private var showsLegacyImport = false
    var body: some View {
        VStack(spacing:0) {
            V6PageHeader(title:"账号与隐私")
            ScrollView {
                VStack(spacing:20) {
                    profileCard
                    syncCard
                    if account.session?.user.childConsent != nil { childConsentCard }
                    managementCard
                    deletionCard
                    privacyCard
                    if let completionMessage {
                        Label(completionMessage,systemImage:"checkmark.circle")
                            .font(.footnote).foregroundStyle(V6ProfileStyle.teal)
                            .frame(maxWidth:.infinity,alignment:.leading)
                    }
                    if let failure {
                        Label(failure,systemImage:"exclamationmark.circle")
                            .font(.footnote).foregroundStyle(V6ProfileStyle.coral)
                            .frame(maxWidth:.infinity,alignment:.leading)
                            .accessibilityAddTraits(.updatesFrequently)
                    }
                }.frame(maxWidth:560).padding(.horizontal,24).padding(.top,16).padding(.bottom,28)
                    .frame(maxWidth:.infinity)
            }.scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively)
        }.foregroundStyle(V6ProfileStyle.ink).tint(V6ProfileStyle.teal)
            .background(V6ProfileStyle.paper.ignoresSafeArea())
            .modifier(V6AuthKeyboardControls(fields:keyboardFields,focus:$focusedField,disabled:busy))
            .onAppear { name = store.current.displayName;city = store.current.city }
            .sheet(isPresented:$showsLegacyImport) { V6LegacyGardenImportSheet() }
            .toolbar(.hidden,for:.navigationBar)
            .sheet(isPresented:Binding(get:{ authFlow != nil },set:{ if !$0 { authFlow = nil } })) { V6CloudAuthSheet(flow:authFlow ?? .reset,onSignedIn:{}) }
            .onDisappear { password = "";consentPassword = "";clearPassword = "";syncTask?.cancel() }
            .alert("清除当前账号的所有花园数据？",isPresented:$showsClearData) {
                Button("取消",role:.cancel) { clearPassword = "" }
                Button("清除所有数据",role:.destructive) {
                    run {
                        try await account.clearAccountData(password:clearPassword)
                        clearPassword = "";showsClearDetails = false
                        completionMessage = "花园数据已清除，账号及个人资料已保留。"
                    }
                }
            } message: {
                Text("将删除云端花园、积分、库存、植物档案、观察记录及本机观察照片，无法撤销。邮箱、昵称、头像和城市保留。")
            }
            .alert(withdrawingChildConsent ? "撤回儿童隐私授权？" : "注销云端账号？",isPresented:$showsDeletion) {
                Button("取消",role:.cancel) {}
                Button(withdrawingChildConsent ? "撤回并删除" : "注销账号",role:.destructive) {
                    run {
                        try await account.deleteAccount(password:withdrawingChildConsent ? consentPassword : password,withdrawingChildConsent:withdrawingChildConsent)
                        password = "";consentPassword = "";onSignOut()
                    }
                }
            } message: {
                Text("云端服务将停止，账号、云端资料和本机此账号的缓存将删除，无法恢复。迁移前的原始备份需自行管理。")
            }
            .confirmationDialog("保存本机待同步记录的备份，再恢复云端花园？",isPresented:$showsCloudReplacement) {
                Button("保存备份并恢复云端") { run { try await account.refreshFromCloud() } }
            }
    }
    private var profileCard: some View {
        card("个人资料",symbol:"person.crop.circle") {
            HStack(spacing:14) {
                V6AvatarView().frame(width:58,height:58)
                VStack(alignment:.leading,spacing:5) {
                    Text(store.current.displayName).font(.title3.bold())
                }
                Spacer(minLength:0)
            }
            VStack(alignment:.leading,spacing:6) {
                Text("登录邮箱").font(.caption.weight(.medium)).foregroundStyle(V6ProfileStyle.muted)
                Text(account.session?.user.email ?? "").font(.subheadline).textSelection(.enabled)
            }.frame(maxWidth:.infinity,alignment:.leading)
                .padding(14).background(V6ProfileStyle.mint.opacity(0.5),in:RoundedRectangle(cornerRadius:16))
            labeledField("昵称") {
                V6AuthInput(symbol:"person") { TextField("输入昵称",text:$name).focused($focusedField,equals:.name).submitLabel(.done).onSubmit { focusedField = nil } }
            }
            labeledField("所在城市") {
                V6AuthInput(symbol:"location") {
                    Picker("所在城市",selection:$city) {
                        Text("请选择城市").tag("")
                        if !city.isEmpty && !V6CityView.suggestedCities.contains(city) { Text(city).tag(city) }
                        ForEach(V6CityView.suggestedCities,id:\.self) { Text($0).tag($0) }
                    }.pickerStyle(.menu).labelsHidden().tint(V6ProfileStyle.ink)
                        .frame(maxWidth:.infinity,alignment:.leading)
                }
                note("用于安排当地的分身变化与回访提醒。")
            }
            V6AuthPrimaryButton(title:"保存资料",busy:busy,
                                disabled:name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty) {
                V6AuthKeyboard.dismiss()
                run { try await account.updateProfile(name:name,city:city) }
            }
        }
    }

    private var syncCard: some View {
        card("花园同步",symbol:"arrow.triangle.2.circlepath",action:syncNow) {
            Button(action:syncNow) {
            HStack(spacing:12) {
                Image(systemName:account.conflict ? "exclamationmark.icloud" : account.online ? "checkmark.icloud" : "icloud.slash")
                    .font(.title2).foregroundStyle(V6ProfileStyle.teal)
                VStack(alignment:.leading,spacing:5) {
                    Text(manuallySyncing ? "正在同步…" : account.status).font(.subheadline.weight(.semibold))
                    if pendingOperations > 0 {
                        Text("还有 \(pendingOperations) 项更改等待同步").font(.caption).foregroundStyle(V6ProfileStyle.muted)
                    }
                }
                Spacer(minLength:0)
                if manuallySyncing || account.syncing { ProgressView().tint(V6ProfileStyle.teal) }
                else { Image(systemName:"arrow.clockwise").foregroundStyle(V6ProfileStyle.teal) }
            }.frame(minHeight:48).contentShape(Rectangle())
            }.buttonStyle(V6PressFeedbackStyle()).disabled(manuallySyncing || busy)
                .accessibilityLabel(manuallySyncing ? "正在同步" : "立即同步花园")
            if let manualSyncResult {
                Label(manualSyncResult,systemImage:manualSyncFailed ? "exclamationmark.circle" : "checkmark.circle")
                    .font(.footnote).foregroundStyle(manualSyncFailed ? V6ProfileStyle.coral : V6ProfileStyle.teal)
                    .accessibilityAddTraits(.updatesFrequently)
            }
            note("进度自动保存。点按可立即检查并查看同步结果。")
            if let error = account.error {
                Label(error,systemImage:"exclamationmark.circle").font(.footnote).foregroundStyle(V6ProfileStyle.coral)
            }
            if account.conflict {
                note("本机记录已保留。恢复云端版本前，会先备份本机的待同步记录。")
                actionRow("备份并恢复云端版本",symbol:"icloud.and.arrow.down") { showsCloudReplacement = true }
                    .disabled(busy)
            }
            if store.canImportLegacyCloudData {
                Divider().overlay(V6ProfileStyle.line)
                actionRow("导入原来的花园",symbol:"tray.and.arrow.down") { showsLegacyImport = true }
                    .disabled(busy)
            }
        }
    }

    private var privacyCard: some View {
        card("隐私与数据",symbol:"lock.shield") {
            V6PrivacyPolicyButton(title:"阅读《隐私政策》")
                .font(.subheadline.weight(.semibold)).frame(maxWidth:.infinity,alignment:.leading)
            Divider().overlay(V6ProfileStyle.line)
            Label("观察照片",systemImage:"photo.on.rectangle").font(.subheadline.weight(.semibold))
            note("照片不随花园进度上传。iCloud 备份将在后续版本提供。")
        }
    }

    private var childConsentCard: some View {
        card("儿童隐私授权",symbol:"person.2.badge.key") {
            if let consent = account.session?.user.childConsent {
                detailRow("授权时间",Date(timeIntervalSince1970:consent.approvedAt).formatted(date:.numeric,time:.shortened))
                detailRow("指引版本",consent.policyVersion)
                detailRow("授权方式",consent.method == "guardian_email" ? "监护人邮件确认" : "家长主动声明")
                V6PrivacyPolicyButton(title:"阅读《儿童隐私保护指引》",kind:.children)
                    .font(.subheadline.weight(.semibold)).frame(maxWidth:.infinity,alignment:.leading)
                DisclosureGroup("撤回授权与删除资料",isExpanded:$showsConsentDetails) {
                    VStack(alignment:.leading,spacing:14) {
                        note("撤回将停止云端服务、注销账号，并删除云端资料及本机该账号缓存。此操作无法恢复，迁移前的原始备份需自行管理。")
                        V6AuthPasswordField(password:$consentPassword,prompt:"输入当前密码",accessibilityTitle:"撤回授权前输入当前密码",focus:$focusedField,field:.consentPassword).submitLabel(.done).onSubmit { focusedField = nil }
                        destructiveButton("撤回授权并删除资料",disabled:consentPassword.isEmpty || busy) {
                            V6AuthKeyboard.dismiss();withdrawingChildConsent = true;showsDeletion = true
                        }
                    }.padding(.top,14)
                }.font(.subheadline.weight(.semibold))
            }
        }
    }

    private var managementCard: some View {
        card("账号管理",symbol:"person.crop.circle.badge.gearshape") {
            actionRow("重置密码",symbol:"key") { authFlow = .reset }.disabled(busy)
            Divider().overlay(V6ProfileStyle.line)
            actionRow("退出登录",symbol:"rectangle.portrait.and.arrow.right",action:onSignOut).disabled(busy)
            note("退出后保留此账号的本机记录，其他账号无法读取。")
        }
    }

    private var deletionCard: some View {
        card("数据与账号删除",symbol:"trash") {
            DisclosureGroup("清除所有数据",isExpanded:$showsClearDetails) {
                VStack(alignment:.leading,spacing:14) {
                    note("保留邮箱、昵称、头像和城市。清空云端花园、积分、库存、植物档案、观察记录及本机观察照片，无法撤销。")
                    if store.current.cloudPendingDataResetID != nil {
                        note("上次清除尚未确认。请重新输入密码重试，确认前自动同步保持暂停。")
                    }
                    V6AuthPasswordField(password:$clearPassword,prompt:"输入当前密码",accessibilityTitle:"清除数据前输入当前密码",focus:$focusedField,field:.clearPassword)
                        .submitLabel(.done).onSubmit { focusedField = nil }
                    destructiveButton("清除所有数据",disabled:clearPassword.isEmpty || busy || manuallySyncing) {
                        focusedField = nil;showsClearData = true
                    }
                }.padding(.top,14)
            }.font(.subheadline.weight(.semibold))
            Divider().overlay(V6ProfileStyle.line)
            DisclosureGroup("注销云端账号",isExpanded:$showsDeletionDetails) {
                VStack(alignment:.leading,spacing:14) {
                    note("注销后将删除账号、云端资料和本机此账号的缓存，无法恢复。迁移前的原始备份需自行管理。")
                    V6AuthPasswordField(password:$password,prompt:"输入当前密码",accessibilityTitle:"注销前输入当前密码",focus:$focusedField,field:.deletionPassword).submitLabel(.done).onSubmit { focusedField = nil }
                    destructiveButton("注销云端账号",disabled:password.isEmpty || busy) {
                        V6AuthKeyboard.dismiss();withdrawingChildConsent = false;showsDeletion = true
                    }
                }.padding(.top,14)
            }.font(.subheadline.weight(.semibold))
        }
    }

    private var keyboardFields: [V6AuthField] {
        var fields: [V6AuthField] = [.name]
        if showsConsentDetails { fields.append(.consentPassword) }
        if showsClearDetails { fields.append(.clearPassword) }
        if showsDeletionDetails { fields.append(.deletionPassword) }
        return fields
    }
    private func syncNow() {
        guard !manuallySyncing, !busy else { return }
        focusedField = nil;manuallySyncing = true;manualSyncResult = nil
        syncTask = Task { @MainActor in
            defer { manuallySyncing = false }
            do {
                try await account.synchronizeNow()
                manualSyncFailed = false
                withAnimation(V6Motion.controls(reduceMotion:true)) { manualSyncResult = "同步完成，所有更改已保存。" }
            } catch is CancellationError { }
            catch {
                manualSyncFailed = true
                withAnimation(V6Motion.controls(reduceMotion:true)) { manualSyncResult = error.localizedDescription }
            }
        }
    }
    private var pendingOperations: Int {
        (store.current.cloudPendingWrites?.count ?? 0) + (store.current.cloudPendingProfile == nil ? 0 : 1)
    }
    private func card<Content:View>(_ title:String,symbol:String,action:(() -> Void)? = nil,@ViewBuilder content:() -> Content) -> some View {
        VStack(alignment:.leading,spacing:18) {
            if let action {
                Button(action:action) {
                    HStack {
                        Label(title,systemImage:symbol).font(.headline)
                        Spacer()
                        Image(systemName:"chevron.right").font(.caption.weight(.semibold))
                    }.frame(minHeight:44).contentShape(Rectangle())
                }.buttonStyle(V6PressFeedbackStyle()).disabled(manuallySyncing || busy)
            } else {
                Label(title,systemImage:symbol).font(.headline).foregroundStyle(V6ProfileStyle.ink)
                    .accessibilityAddTraits(.isHeader)
            }
            content()
        }.frame(maxWidth:.infinity,alignment:.leading).padding(20)
            .background {
                RoundedRectangle(cornerRadius:24).fill(.white.opacity(0.82))
                    .onTapGesture { focusedField = nil }
            }
            .overlay { RoundedRectangle(cornerRadius:24).stroke(V6ProfileStyle.line,lineWidth:1) }
    }
    private func labeledField<Content:View>(_ label:String,@ViewBuilder content:() -> Content) -> some View {
        VStack(alignment:.leading,spacing:8) {
            Text(label).font(.subheadline.weight(.semibold))
            content()
        }
    }
    private func note(_ text:String) -> some View {
        Text(text).font(.footnote).foregroundStyle(V6ProfileStyle.muted)
            .fixedSize(horizontal:false,vertical:true)
    }
    private func detailRow(_ title:String,_ value:String) -> some View {
        VStack(alignment:.leading,spacing:5) {
            Text(title).font(.caption).foregroundStyle(V6ProfileStyle.muted)
            Text(value).font(.subheadline)
        }
    }
    private func actionRow(_ title:String,symbol:String,action:@escaping () -> Void) -> some View {
        Button(action:action) {
            HStack(spacing:12) {
                Image(systemName:symbol).frame(width:22).foregroundStyle(V6ProfileStyle.teal)
                Text(title).font(.subheadline.weight(.semibold))
                Spacer(minLength:8)
                Image(systemName:"chevron.right").font(.caption.weight(.semibold)).foregroundStyle(V6ProfileStyle.muted)
            }.frame(minHeight:44).contentShape(Rectangle())
        }.buttonStyle(V6PressFeedbackStyle())
    }
    private func destructiveButton(_ title:String,disabled:Bool,action:@escaping () -> Void) -> some View {
        Button(role:.destructive,action:action) {
            Text(title).font(.subheadline.weight(.semibold)).frame(maxWidth:.infinity,minHeight:48)
                .background(V6ProfileStyle.coral.opacity(0.1),in:RoundedRectangle(cornerRadius:15))
                .contentShape(Rectangle())
        }.foregroundStyle(.red).buttonStyle(V6PressFeedbackStyle()).disabled(disabled).opacity(disabled ? 0.45 : 1)
    }

    private func run(_ action:@escaping @MainActor () async throws -> Void) {
        guard !busy else { return };busy = true;failure = nil
        Task { @MainActor in defer { busy = false };do { try await action() } catch { failure = error.localizedDescription } }
    }
}
