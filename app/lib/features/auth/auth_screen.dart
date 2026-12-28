import 'auth_page.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../design/soft_components.dart';
import '../../design/tokens.dart';
import '../../shared/public_links.dart';
import '../../state/session_controller.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _passwordConfirmation = TextEditingController();
  final _confirmationKey = GlobalKey<FormFieldState<String>>();
  var _registering = false;
  var _showPassword = false;
  var _showPasswordConfirmation = false;
  String? _ageBand;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _passwordConfirmation.dispose();
    super.dispose();
  }

  Future<void> _submit(SessionController session) async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final email = _email.text.trim();
    final password = _password.text;
    if (_registering) {
      if (session.servicePolicy?.registrationEnabled == false) {
        session.message = '此服務目前未開放新帳號，請先使用訪客模式。';
        setState(() {});
        return;
      }
      if (_ageBand == null) {
        session.message = '請選擇使用者年齡並確認聲明。';
        setState(() {});
        return;
      }
      await session.register(
        email: email,
        password: password,
        ageBand: _ageBand,
      );
    } else {
      await session.login(email: email, password: password);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    final theme = Theme.of(context);
    return AuthPage(
      welcome: !_registering,
      footer: const PrivacySupportLinks(centered: true),
      children: [
        SoftCard(
          borderWidth: 1,
          child: AutofillGroup(
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Room for the hands that reach over the card.
                  if (!_registering)
                    const SizedBox(height: FutureMintTokens.space2),
                  Semantics(
                    header: true,
                    child: Text(
                      _registering ? '建立你的帳號' : '登入',
                      style: theme.textTheme.headlineSmall,
                    ),
                  ),
                  const SizedBox(height: FutureMintTokens.space4),
                  TextFormField(
                    controller: _email,
                    autocorrect: false,
                    textInputAction: TextInputAction.next,
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [
                      AutofillHints.username,
                      AutofillHints.email,
                    ],
                    decoration: const InputDecoration(
                      labelText: '電子郵件',
                      errorMaxLines: 5,
                      hintText: 'name@example.com',
                    ),
                    validator: (value) {
                      final email = value?.trim() ?? '';
                      if (!email.contains('@') || !email.contains('.')) {
                        return '請輸入有效的電子郵件，例如 name@example.com。';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: FutureMintTokens.space4),
                  TextFormField(
                    controller: _password,
                    autocorrect: false,
                    enableSuggestions: false,
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    textInputAction: _registering
                        ? TextInputAction.next
                        : TextInputAction.done,
                    onFieldSubmitted: (_) {
                      if (!_registering && !session.busy) _submit(session);
                    },
                    onChanged: (_) {
                      if (_registering &&
                          _passwordConfirmation.text.isNotEmpty) {
                        _confirmationKey.currentState?.validate();
                      }
                    },
                    obscureText: !_showPassword,
                    autofillHints: [
                      _registering
                          ? AutofillHints.newPassword
                          : AutofillHints.password,
                    ],
                    decoration: InputDecoration(
                      labelText: '密碼',
                      helperText: _registering ? '8–128 個字元，並包含英文字母與數字。' : null,
                      helperMaxLines: 4,
                      errorMaxLines: 5,
                      suffixIcon: IconButton(
                        tooltip: _showPassword ? '隱藏密碼' : '顯示密碼',
                        onPressed: () =>
                            setState(() => _showPassword = !_showPassword),
                        icon: Icon(
                          _showPassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                        ),
                      ),
                    ),
                    validator: (value) {
                      final password = value ?? '';
                      if (password.isEmpty) {
                        return '請輸入密碼。';
                      }
                      if (!_registering) return null;
                      if (password.length < 8 ||
                          !RegExp(r'[A-Za-z]').hasMatch(password) ||
                          !RegExp(r'\d').hasMatch(password)) {
                        return '密碼至少 8 個字元，且需包含英文字母與數字。';
                      }
                      if (password.length > 128) {
                        return '密碼不得超過 128 個字元。';
                      }
                      return null;
                    },
                  ),
                  if (!_registering)
                    if (session.servicePolicy?.mailEnabled == false)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          '目前無法寄信重設密碼，請妥善保存密碼。',
                          style: theme.textTheme.bodySmall,
                        ),
                      )
                    else
                      Align(
                        alignment: Alignment.centerRight,
                        child: InlineLink(
                          onPressed: session.busy
                              ? null
                              : () => session.requestPasswordReset(_email.text),
                          label: '忘記密碼？',
                          atEnd: true,
                        ),
                      ),
                  if (_registering) ...[
                    const SizedBox(height: FutureMintTokens.space4),
                    TextFormField(
                      key: _confirmationKey,
                      controller: _passwordConfirmation,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.next,
                      obscureText: !_showPasswordConfirmation,
                      autofillHints: const [AutofillHints.newPassword],
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      decoration: InputDecoration(
                        labelText: '確認密碼',
                        errorMaxLines: 5,
                        suffixIcon: IconButton(
                          tooltip: _showPasswordConfirmation
                              ? '隱藏確認密碼'
                              : '顯示確認密碼',
                          onPressed: () => setState(() {
                            _showPasswordConfirmation =
                                !_showPasswordConfirmation;
                          }),
                          icon: Icon(
                            _showPasswordConfirmation
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                          ),
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return '請再次輸入密碼。';
                        }
                        if (value != _password.text) {
                          return '兩次輸入的密碼不一致。';
                        }
                        return null;
                      },
                    ),
                  ],
                  if (session.message != null) ...[
                    const SizedBox(height: FutureMintTokens.space4),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        session.message!,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                      ),
                    ),
                  ],
                  if (session.notice != null) ...[
                    const SizedBox(height: FutureMintTokens.space4),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        session.notice!,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                  ],
                  const SizedBox(height: FutureMintTokens.space4),
                  if (_registering) ...[
                    const Text('台灣服務限 15 歲以上；15–17 歲需取得監護人同意。'),
                    const SizedBox(height: FutureMintTokens.space3),
                    Text('年齡聲明', style: theme.textTheme.labelLarge),
                    const SizedBox(height: FutureMintTokens.space2),
                    Semantics(
                      label: '年齡聲明',
                      child: DropdownButtonFormField<String>(
                        key: const Key('registration-age'),
                        initialValue: _ageBand,
                        isExpanded: true,
                        hint: const Text('請選擇年齡'),
                        decoration: const InputDecoration(
                          floatingLabelBehavior: FloatingLabelBehavior.never,
                          errorMaxLines: 5,
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'under-15',
                            child: Text('未滿 15 歲'),
                          ),
                          DropdownMenuItem(
                            value: '15-17',
                            child: Text('15–17 歲'),
                          ),
                          DropdownMenuItem(
                            value: '18-plus',
                            child: Text('18 歲以上'),
                          ),
                        ],
                        onChanged: session.busy
                            ? null
                            : (v) => setState(() => _ageBand = v),
                        validator: (v) => v == null ? '請選擇年齡；送出代表確認聲明。' : null,
                      ),
                    ),
                    const SizedBox(height: FutureMintTokens.space4),
                    if (session.servicePolicy?.mailEnabled == false) ...[
                      Text(
                        _ageBand == '15-17'
                            ? '建立帳號後，請家長或法定代理人在 App 內確認同意，即可繼續設定，不需要寄信。'
                            : '目前採免寄信註冊，信箱只作登入識別、不驗證所有權。沒有寄信重設密碼功能，請妥善保存密碼。',
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: FutureMintTokens.space4),
                    ],
                  ],

                  FilledButton(
                    key: const Key('auth-submit'),
                    onPressed:
                        session.busy ||
                            (_registering &&
                                session.servicePolicy?.registrationEnabled ==
                                    false)
                        ? null
                        : () => _submit(session),
                    child: Text(
                      session.busy
                          ? '正在處理…'
                          : _registering
                          ? '建立帳號'
                          : '登入',
                    ),
                  ),
                  const SizedBox(height: FutureMintTokens.space3),
                  OutlinedButton(
                    onPressed: session.busy
                        ? null
                        : () => setState(() {
                            _registering = !_registering;
                            _passwordConfirmation.clear();
                            _showPasswordConfirmation = false;
                            _showPassword = false;
                            session.message = null;
                            session.notice = null;
                          }),
                    child: Text(_registering ? '返回登入' : '建立帳號'),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (!_registering) ...[
          const SizedBox(height: 12),
          TextButton(
            onPressed: session.busy ? null : session.continueAsGuest,
            child: const Text('先以訪客試用'),
          ),
          Text(
            '關閉 App 或切換帳號後，訪客資料會清除。',
            style: theme.textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
        ],
      ],
    );
  }
}
