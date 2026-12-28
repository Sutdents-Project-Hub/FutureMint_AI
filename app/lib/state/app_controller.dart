import 'dart:async';
import '../core/ai_notice_prefs.dart';
import '../core/ai_settings.dart';
import '../core/chatgpt_oauth.dart';
import 'theme_preference.dart';
import 'dart:convert';
import '../auth/session_store.dart';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../core/future_mint_repository.dart';
import '../core/models.dart';
import '../core/release_config.dart';
import '../data/api_repository.dart';
import '../auth/auth_models.dart';
import '../auth/service_policy.dart';
import '../core/launch_models.dart';
import '../reminders/subscription_reminders.dart';

class AppController extends ChangeNotifier {
  AppController({
    required this.repository,
    required this.mode,
    this.accountEmail,
    this.onExit,
    this.onUnauthorized,
    this.aiConsent = const AiConsentStatus.notGranted(),
    this.onAiConsentChanged,
    this.onReadAiConsent,
    this.onDeleteAccount,
    this.servicePolicy,
    this.themePreference,
    this.reminders,
    this.onGuardianWithdrawn,
    this.onEligibilityChanged,
    this.canWrite = true,
    this.onViewEligibility,
    this.intentStore,
    this.intentOwner,
    this.webAuth = const FlutterChatGptWebAuth(),
    this.appLinkHost,
    this.apiBaseUri,
    this.httpsCallbackSupported,
  });

  FutureMintRepository repository;
  final AppMode mode;
  final String? accountEmail;
  final Future<void> Function()? onExit;
  final Future<void> Function()? onUnauthorized;
  final Future<AiConsentStatus> Function(bool granted)? onAiConsentChanged;
  final Future<AiConsentStatus> Function()? onReadAiConsent;
  final Future<void> Function(String password)? onDeleteAccount;
  final ServicePolicy? servicePolicy;
  final SubscriptionReminders? reminders;
  final Future<void> Function()? onGuardianWithdrawn;
  final Future<void> Function()? onEligibilityChanged;
  final VoidCallback? onViewEligibility;
  final bool canWrite;
  final PendingIntentPersistence? intentStore;
  final String? intentOwner;
  final ChatGptWebAuth webAuth;
  final String? appLinkHost;
  final Uri? apiBaseUri;
  final bool? httpsCallbackSupported;
  final ThemePreference? themePreference;

  bool get supportsChatGptHttpsCallback =>
      httpsCallbackSupported ?? defaultHttpsCallbackSupported();

  String? get chatGptLinkHost => ReleaseConfig.resolveChatGptLinkHost(
    appLinkHost: appLinkHost ?? ReleaseConfig.current.appLinkHost,
    apiBaseUri:
        apiBaseUri ??
        (repository is ApiRepository
            ? (repository as ApiRepository).baseUri
            : ReleaseConfig.current.apiBaseUri),
  );

  /// Whether this build can open the ChatGPT connection page.
  bool get canLinkChatGpt =>
      !kIsWeb &&
      chatGptLinkHost != null &&
      aiSettings?.chatgpt?.enabled == true;
  ThemeMode _localMode = ThemeMode.system;
  ThemeMode get themeMode => themePreference?.mode ?? _localMode;

  AiSettings? aiSettings;
  bool aiSettingsFailed = false;
  ServicePolicy? get activePolicy => aiSettings?.policy ?? servicePolicy;
  bool get aiAvailable => !aiSettingsFailed && (aiSettings?.available ?? true);
  String? aiFieldError;
  int _aiRevision = 0;
  int get aiRevision => _aiRevision;

  /// With [keepOnFailure], a passing outage leaves the settings already
  /// confirmed in place. The API still checks consent on every AI request.
  Future<void> loadAiSettings({bool keepOnFailure = false}) async {
    final repo = repository;
    if (mode != AppMode.authenticated || repo is! AiSettingsRepository) return;
    final revision = ++_aiRevision;
    try {
      final result = await (repo as AiSettingsRepository).getAiSettings();
      if (_disposed || revision != _aiRevision) return;
      _replaceSettings(result);
    } catch (e) {
      if (_disposed || revision != _aiRevision) return;
      if (e is ApiException && e.code == 'unauthorized') rethrow;
      if (keepOnFailure &&
          aiSettings != null &&
          !aiSettingsFailed &&
          e is ApiException &&
          e.retryable) {
        return;
      }
      aiSettingsFailed = true;
      applyAiConsent(const AiConsentStatus.notGranted());
    }
  }

  void _replaceSettings(AiSettings? next) {
    final previous = aiSettings;
    final oldVersion = activePolicy?.aiPolicyVersion;
    aiSettings = next;
    aiSettingsFailed = _withdrawalOpen;
    if (previous?.source != next?.source ||
        previous?.provider != next?.provider ||
        previous?.model != next?.model ||
        oldVersion != activePolicy?.aiPolicyVersion ||
        !aiAvailable ||
        activePolicy?.reviewed == false) {
      applyAiConsent(const AiConsentStatus.notGranted());
    } else {
      _notifyListeners();
    }
  }

  /// Applies a consent status read from the server only when it still matches
  /// the policy of the provider in use.
  void applyServerConsent(AiConsentStatus consent) {
    // Only a confirmed withdrawal settles an open one: a status read may still
    // show the consent the user already withdrew here.
    if (_withdrawalOpen) return _keepAiOffUntilWithdrawn();
    final policy = activePolicy;
    final valid =
        canWrite &&
        aiAvailable &&
        (policy == null ||
            (policy.reviewed &&
                consent.policyVersion == policy.aiPolicyVersion));
    applyAiConsent(valid ? consent : const AiConsentStatus.notGranted());
  }

  /// A withdrawal the server has not confirmed yet. AI stays off on this
  /// device, also after closing the app, until sending it again succeeds.
  bool _withdrawalOpen = false;

  /// The withdrawal being sent, kept on the device like [_sendingDraft].
  bool _sendingWithdrawal = false;

  void _keepAiOffUntilWithdrawn() {
    _withdrawalOpen = true;
    aiSettingsFailed = true;
    applyAiConsent(const AiConsentStatus.notGranted());
  }

  Future<void> _sendWithdrawal() async {
    final result = await onAiConsentChanged!(false);
    if (result.granted) {
      throw const ApiException(
        code: 'invalid_response',
        message: '服務回覆格式異常，請稍後再試。',
        retryable: true,
      );
    }
    // A status read that started before this answer is older than it.
    ++_aiRevision;
    _withdrawalOpen = false;
  }

  Future<void> _withdrawAiConsent() async {
    ++_aiRevision;
    _sendingWithdrawal = true;
    await _rememberIntents();
    try {
      await _sendWithdrawal();
      applyAiConsent(const AiConsentStatus.notGranted());
    } catch (error) {
      // Whatever went wrong, the user has withdrawn: AI stays off here. A
      // status read could still show the consent from before, so the
      // withdrawal is repeated instead.
      _keepAiOffUntilWithdrawn();
      if (error is ApiException && error.code == 'unauthorized') rethrow;
      await _reloadAiSettings();
    } finally {
      _sendingWithdrawal = false;
      await _rememberIntents();
    }
  }

  Future<void> _finishWithdrawal() async {
    try {
      await _sendWithdrawal();
    } catch (error) {
      if (error is ApiException && error.code == 'unauthorized') rethrow;
      throw const FormatException('還沒確認撤回是否完成，這台裝置已先停用 AI。請到「AI 助理」重新載入。');
    }
    aiSettingsFailed = false;
    await _rememberIntents();
  }

  bool _settlingWithdrawal = false;

  /// Repeats an open withdrawal in the background: a slow answer must not keep
  /// the user from their records. A failure leaves AI off.
  Future<void> _settleWithdrawal() async {
    if (_disposed ||
        !_withdrawalOpen ||
        _settlingWithdrawal ||
        onAiConsentChanged == null) {
      return;
    }
    _settlingWithdrawal = true;
    try {
      await _reloadAiSettings();
    } catch (error) {
      if (error is ApiException && error.code == 'unauthorized') {
        await onUnauthorized?.call();
      }
    } finally {
      _settlingWithdrawal = false;
    }
  }

  Future<void> _reloadAiSettings() async {
    try {
      if (_withdrawalOpen) await _finishWithdrawal();
      await loadAiSettings();
      final read = onReadAiConsent;
      if (_disposed || aiSettingsFailed) return;
      if (read == null) {
        applyAiConsent(const AiConsentStatus.notGranted());
        return;
      }
      final revision = _aiRevision;
      final consent = await read();
      if (_disposed || revision != _aiRevision) return;
      applyServerConsent(consent);
    } catch (_) {
      applyAiConsent(const AiConsentStatus.notGranted());
      rethrow;
    }
  }

  Future<bool> retryAiSettings() => _perform(_reloadAiSettings);

  /// The request may have been applied even though no usable answer came back.
  static const _unknownOutcome = {
    'request_timeout',
    'network_error',
    'invalid_response',
    'internal_error',
    'request_failed',
  };

  /// The same question for a write that carries an idempotency key: sending it
  /// again is safe, so any retryable failure counts as "maybe applied".
  static bool _maybeSaved(ApiException error) =>
      _unknownOutcome.contains(error.code) ||
      (error.retryable && error.code != 'rate_limited');

  /// Refusals given before the request itself is looked at. They say nothing
  /// about an earlier attempt of the same operation.
  static const _accessRefusals = {
    'unauthorized',
    'rate_limited',
    'email_verification_required',
    'age_declaration_required',
    'guardian_consent_required',
  };

  /// Keys of writes that got no usable answer. They may already be stored, so
  /// only the same content with the same key may be sent again.
  final Set<String> _uncertainKeys = {};

  /// Whether the write behind [key] may be stored although [error] came back.
  bool _mayBeStored(String key, Object error) {
    if (error is ApiException) {
      if (_maybeSaved(error)) _uncertainKeys.add(key);
      if (_maybeSaved(error) || _accessRefusals.contains(error.code)) {
        return _uncertainKeys.contains(key);
      }
    }
    _uncertainKeys.remove(key);
    return false;
  }

  Future<bool> updateAiSettings(
    Future<AiSettings> Function(AiSettingsRepository) send, {
    bool removal = false,
  }) async {
    final repo = repository;
    if (mode != AppMode.authenticated ||
        repo is! AiSettingsRepository ||
        aiSettingsFailed ||
        aiSettings == null ||
        // Deleting a saved key stays possible after eligibility changes.
        !(aiSettings!.allowed || removal)) {
      return false;
    }
    return _perform(() async {
      aiFieldError = null;
      ++_aiRevision;
      try {
        final next = await send(repo as AiSettingsRepository);
        if (!_disposed) _replaceSettings(next);
      } on ApiException catch (e) {
        if (e.code == 'ai_key_invalid' || e.code == 'ai_model_unavailable') {
          aiFieldError = e.code;
          return;
        }
        // A clear refusal (vendor unreachable, too many tries) changed nothing,
        // so the AI in use keeps working. Otherwise ask the server again.
        if (_unknownOutcome.contains(e.code)) await _reloadAiSettings();
        rethrow;
      } catch (_) {
        aiSettingsFailed = true;
        applyAiConsent(const AiConsentStatus.notGranted());
        throw const FormatException('請重新載入 AI 設定。');
      }
    }, write: !removal).then((ok) => ok && aiFieldError == null);
  }

  Future<AiChatGptAuthorization?> authorizeChatGpt() async {
    final repo = repository;
    if (mode != AppMode.authenticated ||
        repo is! AiSettingsRepository ||
        aiSettingsFailed ||
        aiSettings == null ||
        !aiSettings!.allowed) {
      return null;
    }
    AiChatGptAuthorization? result;
    final ok = await _perform(() async {
      result = await (repo as AiSettingsRepository).authorizeChatGpt();
    }, write: true);
    return ok ? result : null;
  }

  /// Lets a refresh under way finish, such as the one that starts when the app
  /// returns from the browser. Every request has a time limit, so this ends.
  Future<void> whenIdle() async {
    while (busy && !_disposed) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  void reportAiError(String message) {
    if (_disposed) return;
    errorMessage = message;
    _notifyListeners();
  }

  bool _giftNoticeHandled = false;
  bool _giftNoticePresenting = false;
  bool _chatGptFirstConnectHandled = false;

  String? get noticeAccountId => intentOwner ?? accountEmail ?? profile?.userId;

  bool get canConsiderGiftNotice =>
      !_disposed &&
      !_giftNoticeHandled &&
      !_giftNoticePresenting &&
      mode == AppMode.authenticated &&
      canWrite &&
      initialized &&
      profile != null &&
      dashboard != null &&
      !aiSettingsFailed &&
      aiSettings?.giftUsable == true &&
      noticeAccountId != null;

  bool get isPresentingGiftNotice => _giftNoticePresenting;
  void setPresentingGiftNotice(bool value) {
    _giftNoticePresenting = value;
  }

  void markGiftNoticeHandledInMemory() {
    _giftNoticeHandled = true;
  }

  Future<bool> consumeChatGptFirstConnectNotice() async {
    if (_chatGptFirstConnectHandled) return false;
    _chatGptFirstConnectHandled = true;
    final owner = noticeAccountId;
    if (owner == null) return true;
    try {
      if (await AiNoticePrefs.hasSeenChatGptFirstConnect(owner)) return false;
      await AiNoticePrefs.markChatGptFirstConnectSeen(owner);
    } catch (_) {
      // Best-effort local preference; show the confirmation once in session.
    }
    return true;
  }

  SubscriptionCollection subscriptions = const SubscriptionCollection(
    items: [],
    legacyCandidates: [],
  );
  String? nextEventsCursor;
  bool summariesLoaded = false;
  int _snapshotGeneration = 0;
  ({String symbol, InvestmentOrderSide side, int quantity, String key})?
  _pendingOrder;
  bool get hasPendingOrder => _pendingOrder != null;

  /// Key of the order confirmed last on this device.
  String? lastOrderKey;
  ({
    SubscriptionInput input,
    CaptureDraft? initialPayment,
    String? legacyPaymentId,
    String key,
    String fingerprint,
  })?
  _pendingSubscription;
  bool get hasPendingSubscription => _pendingSubscription != null;
  String _subscriptionFingerprint(
    SubscriptionInput input,
    CaptureDraft? payment,
    String? legacy,
  ) => jsonEncode({
    'input': input.toJson(),
    'payment': payment?.toJson(),
    'legacy': legacy,
  });
  Future<void> restorePendingIntents() async {
    final owner = intentOwner, store = intentStore;
    if (owner == null || store == null) return;
    final raw = await store.readPending(owner);
    if (raw == null) return;
    final j = jsonDecode(raw) as Map<String, dynamic>;
    if (j['owner'] != owner) throw const FormatException('待確認操作的帳號不一致，請重新登入。');
    if (j['withdrawal'] == true) _keepAiOffUntilWithdrawn();
    if (j['order'] case final Map<String, dynamic> o) {
      _pendingOrder = (
        symbol: o['symbol'] as String,
        side: InvestmentOrderSide.values.byName(o['side'] as String),
        quantity: o['quantity'] as int,
        key: o['key'] as String,
      );
      _uncertainKeys.add(_pendingOrder!.key);
    }
    if (j['subscription'] case final Map<String, dynamic> s) {
      final i = s['input'] as Map<String, dynamic>;
      final input = SubscriptionInput(
        name: i['name'] as String,
        amountMinor: i['amountMinor'] as int,
        billingCycle: BillingCycle.values.byName(i['billingCycle'] as String),
        anchorDate: DateTime.parse(i['anchorDate'] as String),
      );
      final payment = s['payment'] == null
          ? null
          : CaptureDraft.fromJson(s['payment'] as Map<String, dynamic>);
      final legacy = s['legacy'] as String?;
      _pendingSubscription = (
        input: input,
        initialPayment: payment,
        legacyPaymentId: legacy,
        key: s['key'] as String,
        fingerprint: _subscriptionFingerprint(input, payment, legacy),
      );
      _uncertainKeys.add(_pendingSubscription!.key);
    }
    if (j['drafts'] case final List<dynamic> saved when saved.isNotEmpty) {
      final drafts = [
        for (final item in saved)
          CaptureDraft.fromJson(item as Map<String, dynamic>),
      ];
      _lockDrafts(drafts);
    }
  }

  void _lockDrafts(List<CaptureDraft> drafts) {
    _uncertainKeys.addAll(drafts.map(_draftKey));
    captureResult = CaptureResult(drafts: drafts);
    noticeMessage = '上次有紀錄還沒確認是否存到，請到「記帳」頁按「再次確認」。';
  }

  /// Takes the place of [previous], which stayed usable while this controller
  /// was loading. A request still on its way there counts as unconfirmed, as
  /// its answer will reach a closed controller. [aiRevision] is the one
  /// [previous] had when loading began.
  void takeOver(AppController previous, {required int aiRevision}) {
    if (intentOwner == null || previous.intentOwner != intentOwner) return;
    _pendingOrder = previous._pendingOrder;
    _pendingSubscription = previous._pendingSubscription;
    _uncertainKeys
      ..clear()
      ..addAll([?_pendingOrder?.key, ?_pendingSubscription?.key]);
    final drafts = previous._openDrafts;
    if (drafts.isNotEmpty) {
      _lockDrafts(drafts);
    } else {
      captureResult = null;
    }
    if (previous._withdrawalOpen || previous._sendingWithdrawal) {
      _keepAiOffUntilWithdrawn();
      unawaited(_settleWithdrawal());
    } else if (previous._aiRevision != aiRevision &&
        !previous.aiConsent.granted) {
      applyAiConsent(const AiConsentStatus.notGranted());
    }
    unawaited(_rememberIntents());
  }

  /// Drafts that may already be stored, including the one being sent.
  List<CaptureDraft> get _openDrafts => [
    for (final draft in captureResult?.drafts ?? const <CaptureDraft>[])
      if (isUnconfirmed(draft) && draft.draftId != _sendingDraft?.draftId)
        draft,
    ?_sendingDraft,
  ];

  Future<void> _persistPendingIntents() async {
    final owner = intentOwner, store = intentStore;
    // A closed controller must not overwrite what its successor keeps. What it
    // stored before sending stays, and is confirmed again later.
    if (_disposed || owner == null || store == null) return;
    final order = _pendingOrder, subscription = _pendingSubscription;
    final drafts = _openDrafts;
    final withdrawal = _sendingWithdrawal || _withdrawalOpen;
    if (order == null &&
        subscription == null &&
        drafts.isEmpty &&
        !withdrawal) {
      await store.clearPending(owner);
      return;
    }
    await store.writePending(
      owner,
      jsonEncode({
        'owner': owner,
        if (withdrawal) 'withdrawal': true,
        if (order != null)
          'order': {
            'symbol': order.symbol,
            'side': order.side.name,
            'quantity': order.quantity,
            'key': order.key,
          },
        if (subscription != null)
          'subscription': {
            'input': subscription.input.toJson(),
            'payment': subscription.initialPayment?.toJson(),
            'legacy': subscription.legacyPaymentId,
            'key': subscription.key,
          },
        if (drafts.isNotEmpty)
          'drafts': [for (final draft in drafts) _draftJson(draft)],
      }),
    );
  }

  /// The draft with its times in UTC. A stored draft must still name the same
  /// moments after the phone moves to another time zone.
  static Map<String, dynamic> _draftJson(CaptureDraft draft) {
    String utc(DateTime value) => value.toUtc().toIso8601String();
    final recurrence = draft.recurrence, next = recurrence?.nextBillingAt;
    return {
      ...draft.toJson(),
      'occurredAt': utc(draft.occurredAt),
      if (recurrence != null && next != null)
        'recurrence': {...recurrence.toJson(), 'nextBillingAt': utc(next)},
    };
  }

  /// Record type shown on the records page; null shows everything.
  MoneyEventType? eventFilter;
  bool filterBusy = false;

  /// Pages of [eventFilter] fetched from the server. Null while the loaded
  /// history is already complete, or before the first page arrives.
  MoneyEventPage? _filteredPage;

  /// Numbers each filtered request, so only the latest one may answer.
  int _filterQuery = 0;

  /// Mirrors one saved change in every loaded list when a refresh failed.
  void _applyEventLocally(String id, MoneyEvent? saved) {
    // A page requested before this change would bring the old state back.
    _filterQuery++;
    filterBusy = false;
    List<MoneyEvent> merge(List<MoneyEvent> items, {MoneyEventType? type}) => [
      if (saved != null && (type == null || saved.type == type)) saved,
      for (final event in items)
        if (event.id != id) event,
    ];
    events = merge(events);
    final page = _filteredPage;
    if (page != null) {
      _filteredPage = MoneyEventPage(
        merge(page.items, type: eventFilter),
        page.nextCursor,
      );
    }
  }

  List<MoneyEvent> get visibleEvents {
    final type = eventFilter;
    if (type == null) return events;
    return {
      for (final event in [...events, ...?_filteredPage?.items])
        if (event.type == type) event.id: event,
    }.values.toList();
  }

  bool get hasMoreEvents =>
      nextEventsCursor != null &&
      (eventFilter == null ||
          _filteredPage == null ||
          _filteredPage!.nextCursor != null);

  /// Filters records. When older pages are still unread, the server is asked
  /// for this type, so a filter never hides records that exist.
  Future<void> setEventFilter(MoneyEventType? type) async {
    if (eventFilter == type) return;
    eventFilter = type;
    _filteredPage = null;
    _filterQuery++;
    filterBusy = false;
    _notifyListeners();
    await _loadFilteredPageOrNotice();
  }

  Future<void> _loadFilteredPageOrNotice() async {
    if (eventFilter == null || nextEventsCursor == null) return;
    try {
      await _loadFilteredPage();
    } catch (error) {
      if (_disposed) return;
      await _handlePartialFailure(
        error,
        notice: '暫時無法載入這個分類的全部紀錄，請按「載入更多紀錄」重試。',
      );
      _notifyListeners();
    }
  }

  Future<void> _loadFilteredPage() async {
    final type = eventFilter, source = repository;
    if (type == null || source is! LaunchRepository) return;
    final query = ++_filterQuery;
    final current = _filteredPage;
    filterBusy = true;
    _notifyListeners();
    try {
      final page = await (source as LaunchRepository).listMoneyEventPage(
        cursor: current?.nextCursor,
        type: type,
      );
      if (_disposed || query != _filterQuery) return;
      _filteredPage = MoneyEventPage([
        ...?current?.items,
        ...page.items,
      ], page.nextCursor);
    } catch (error) {
      final expired = error is ApiException && error.code == 'unauthorized';
      if (!expired && (_disposed || query != _filterQuery)) return;
      rethrow;
    } finally {
      if (query == _filterQuery) {
        filterBusy = false;
        _notifyListeners();
      }
    }
  }

  bool initialized = false;
  bool busy = false;
  String? errorMessage;
  String? noticeMessage;
  UserProfile? profile;
  DashboardSummary? dashboard;
  List<MoneyEvent> events = const [];
  CaptureResult? captureResult;
  MoneyEvent? lastSavedEvent;
  Lesson? lesson;
  FinancialInsights? insights;
  LearningPlan? learningPlan;
  FutureSeedPreview? futureSeedPreview;
  InvestmentSimulation? investmentSimulation;
  InvestmentLab? investmentLab;
  PracticeDiceEvent? practiceDiceEvent;
  CoachReply? coachReply;
  CoachReply? diceCoachReply;
  CoachReply? learningCoachReply;
  FamilyOverview? familyOverview;
  AiConsentStatus aiConsent;
  bool _disposed = false;
  bool get isDisposed => _disposed;

  void _notifyListeners() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  bool get isAiEnabled =>
      canWrite &&
      (mode != AppMode.authenticated || (aiAvailable && aiConsent.granted));
  bool get canManageAiConsent =>
      mode == AppMode.authenticated && onAiConsentChanged != null;
  bool get canDeleteAccount =>
      mode == AppMode.authenticated && onDeleteAccount != null;

  bool _blockAiWhenDisabled() {
    if (isAiEnabled) return false;
    errorMessage = aiSettings?.activeGiftEnded == true
        ? aiErrorMessage('ai_gift_ended')!
        : aiSettings?.activeNeedsReconnect == true
        ? aiErrorMessage('ai_chatgpt_reconnect')!
        : '尚未啟用 AI。你仍可使用非 AI 功能，請在設定查看資料用途後再決定。';
    _notifyListeners();
    return true;
  }

  void _clearAiState() {
    final drafts = captureResult?.drafts ?? const <CaptureDraft>[];
    if (drafts.any((draft) => draft.source != CaptureSource.manual)) {
      // A draft that may already be saved stays: dropping it would lose the
      // key that keeps a second try from recording it twice.
      final kept = drafts.where((draft) => isUnconfirmed(draft)).toList();
      captureResult = kept.isEmpty ? null : CaptureResult(drafts: kept);
    }
    lesson = null;
    learningPlan = null;
    coachReply = null;
    diceCoachReply = null;
    learningCoachReply = null;
  }

  Future<bool> _perform(
    Future<void> Function() operation, {
    bool write = false,
  }) async {
    if (_disposed || busy) return false;
    if (write && !canWrite) {
      errorMessage = '目前僅可查看既有資料；請先完成年齡與監護人同意。';
      _notifyListeners();
      return false;
    }
    busy = true;
    errorMessage = null;
    _notifyListeners();
    try {
      await operation();
      return true;
    } catch (error) {
      errorMessage = switch (error) {
        FormatException(:final message) => message,
        ApiException(:final message) => message,
        _ => '目前無法完成操作，請稍後再試。',
      };
      if (error case ApiException(code: 'unauthorized')) {
        await onUnauthorized?.call();
      } else if (_disposed) {
        // Reminders and eligibility now belong to whoever signed in since.
        return false;
      } else if (error is ApiException &&
          (error.code == 'age_declaration_required' ||
              error.code == 'guardian_consent_required')) {
        await reminders?.clear();
        await onEligibilityChanged?.call();
      } else if (error is ApiException &&
          (error.code == 'ai_consent_required' ||
              error.code == 'ai_policy_changed')) {
        // The server is authoritative when a policy version changes while the
        // app is open. Fail closed locally and ask for fresh consent. A status
        // read that started earlier must not switch AI back on.
        ++_aiRevision;
        aiConsent = const AiConsentStatus.notGranted();
        _clearAiState();
      } else if (error is ApiException &&
          (error.code == 'ai_gift_ended' ||
              error.code == 'ai_chatgpt_reconnect')) {
        // Stop offering the refused source first: the reload may fail.
        final current = aiSettings;
        if (current != null) _replaceSettings(current.refused(error.code));
        try {
          await loadAiSettings(keepOnFailure: true);
        } on ApiException {
          await onUnauthorized?.call();
        }
      }
      return false;
    } finally {
      busy = false;
      _notifyListeners();
    }
  }

  Future<void> _run(
    Future<void> Function() operation, {
    bool write = false,
  }) async {
    await _perform(operation, write: write);
  }

  Future<void> _handlePartialFailure(
    Object error, {
    required String notice,
  }) async {
    if (error case ApiException(code: 'unauthorized')) {
      await onUnauthorized?.call();
      return;
    }
    noticeMessage = notice;
  }

  Future<void> initialize() async {
    await _run(_load);
    unawaited(_settleWithdrawal());
  }

  Future<void> _load() async {
    await refresh();
    initialized = true;
    if (!canWrite) {
      noticeMessage = '目前為唯讀模式；你可以查看、匯出、刪除既有紀錄及停用訂閱。請先完成監護人同意才可新增資料。';
    }
  }

  /// Pull-to-refresh: reloads data without leaving the current page.
  Future<void> reload() async {
    await _run(refresh);
    unawaited(_settleWithdrawal());
  }

  Future<void> refresh() async {
    final generation = ++_snapshotGeneration;
    final reminderGeneration = reminders?.bindingGeneration;
    final launch = repository is LaunchRepository
        ? repository as LaunchRepository
        : null;
    final results = await Future.wait<Object>([
      repository.getProfile(),
      launch == null
          ? repository.listMoneyEvents()
          : launch.listMoneyEventPage(),
      repository.getDashboard(),
      repository.getInsights(),
      if (launch != null) launch.getSubscriptions(),
    ]);
    if (_disposed || generation != _snapshotGeneration) return;
    profile = results[0] as UserProfile;
    if (results[1] is MoneyEventPage) {
      final page = results[1] as MoneyEventPage;
      events = page.items;
      nextEventsCursor = page.nextCursor;
    } else {
      events = results[1] as List<MoneyEvent>;
    }
    _filteredPage = null;
    _filterQuery++;
    filterBusy = false;
    unawaited(_loadFilteredPageOrNotice());
    dashboard = results[2] as DashboardSummary;
    insights = results[3] as FinancialInsights;
    if (launch != null) subscriptions = results[4] as SubscriptionCollection;
    summariesLoaded = true;
    if (reminders != null &&
        reminderGeneration == reminders!.bindingGeneration &&
        (intentOwner == null || reminders!.isBoundTo(intentOwner!))) {
      try {
        await reminders!.synchronize(subscriptions.items);
      } catch (_) {
        noticeMessage = '本機提醒暫時無法更新；App 內仍可查看訂閱。';
      }
    }
  }

  Future<void> loadMoreEvents() => _run(() async {
    if (eventFilter != null) return _loadFilteredPage();
    final cursor = nextEventsCursor, launch = repository;
    if (cursor == null || launch is! LaunchRepository) return;
    final generation = _snapshotGeneration;
    final page = await (launch as LaunchRepository).listMoneyEventPage(
      cursor: cursor,
    );
    if (_disposed || generation != _snapshotGeneration) return;
    final ids = events.map((e) => e.id).toSet();
    events = [...events, ...page.items.where((e) => !ids.contains(e.id))];
    nextEventsCursor = page.nextCursor;
  });

  /// Drafts whose save got no usable answer. They may already be recorded, so
  /// only the same content with the same key may be sent again.
  bool isUnconfirmed(CaptureDraft draft) =>
      _uncertainKeys.contains(_draftKey(draft));
  static String _draftKey(CaptureDraft draft) => 'capture-${draft.draftId}';

  /// The draft being sent, kept on the device in case the app closes before
  /// the answer arrives.
  CaptureDraft? _sendingDraft;

  static const _notRemembered = '裝置無法保存待確認的操作；確認結果前請不要關閉 App。';

  /// Saving a record or withdrawing consent must not fail because the device
  /// could not store it.
  Future<void> _rememberIntents() async {
    try {
      await _persistPendingIntents();
      if (noticeMessage == _notRemembered) noticeMessage = null;
    } catch (_) {
      noticeMessage = _notRemembered;
    }
  }

  bool get hasUnconfirmedDraft =>
      captureResult?.drafts.any(isUnconfirmed) ?? false;

  void startManualCapture() {
    if (busy || !canWrite || hasUnconfirmedDraft) return;
    clearMessages();
    lastSavedEvent = null;
    captureResult = CaptureResult(
      drafts: [
        CaptureDraft(
          draftId: 'manual-${DateTime.now().microsecondsSinceEpoch}',
          type: MoneyEventType.expense,
          currency: 'TWD',
          category: MoneyCategory.other,
          occurredAt: DateTime.now(),
          confidence: 1,
          missingFields: const ['amountMinor'],
          needsConfirmation: true,
          source: CaptureSource.manual,
        ),
      ],
    );
    _notifyListeners();
  }

  Future<bool> saveSubscription(
    SubscriptionInput input, {
    String? id,
    String? idempotencyKey,
    String? legacyPaymentId,
    CaptureDraft? initialPayment,
  }) => _perform(() async {
    final launch = repository as LaunchRepository;
    if (id != null) {
      await launch.updateSubscription(id, input);
    } else {
      final originalPayment = initialPayment;
      final normalizedPayment = originalPayment == null
          ? null
          : CaptureDraft.fromJson(_draftJson(originalPayment));
      final fingerprint = _subscriptionFingerprint(
            input,
            normalizedPayment,
            legacyPaymentId,
          ),
          pending = _pendingSubscription;
      if (pending != null && pending.fingerprint != fingerprint) {
        throw const FormatException('上一筆訂閱仍待確認；請先按「重試原訂閱」確認結果，再建立新的訂閱。');
      }
      final intent =
          pending ??
          (
            input: input,
            initialPayment: normalizedPayment,
            legacyPaymentId: legacyPaymentId,
            key:
                idempotencyKey ??
                'subscription-${DateTime.now().microsecondsSinceEpoch}',
            fingerprint: fingerprint,
          );
      _pendingSubscription = intent;
      await _commitPendingSubscription();
    }
    try {
      await refresh();
    } catch (e) {
      await _handlePartialFailure(e, notice: '訂閱已儲存；摘要暫時無法更新，請重新整理。');
    }
  }, write: true);
  Future<void> _commitPendingSubscription() async {
    final intent = _pendingSubscription!;
    await _persistPendingIntents();
    try {
      await (repository as LaunchRepository).createSubscription(
        intent.input,
        idempotencyKey: intent.key,
        legacyPaymentId: intent.legacyPaymentId,
        initialPayment: intent.initialPayment,
      );
      _uncertainKeys.remove(intent.key);
      _pendingSubscription = null;
      try {
        await _persistPendingIntents();
      } catch (_) {
        noticeMessage = '訂閱已儲存，但裝置尚未清除待確認資訊；下次會以原操作確認結果。';
      }
    } catch (error) {
      if (!_mayBeStored(intent.key, error)) {
        _pendingSubscription = null;
        await _persistPendingIntents();
      }
      rethrow;
    }
  }

  Future<bool> retryPendingSubscription() => _perform(() async {
    if (_pendingSubscription == null) return;
    await _commitPendingSubscription();
    try {
      await refresh();
    } catch (e) {
      await _handlePartialFailure(e, notice: '訂閱已儲存；摘要暫時無法更新，請重新整理。');
    }
  }, write: true);
  Future<bool> deactivateSubscription(String id) => _perform(() async {
    await (repository as LaunchRepository).deactivateSubscription(id);
    await refresh();
  });
  Future<bool> setRemindersEnabled(bool enabled) => _perform(() async {
    if (reminders == null || !reminders!.supported) {
      throw const FormatException('此平台保留 App 內提醒。');
    }
    if (intentOwner != null && !reminders!.isBoundTo(intentOwner!)) return;
    final binding = reminders!.bindingGeneration;
    await reminders!.setEnabled(enabled);
    if (_disposed || binding != reminders!.bindingGeneration) return;
    await reminders!.synchronize(subscriptions.items);
    if (enabled && !reminders!.enabled) {
      noticeMessage = '尚未允許通知；可在此開啟系統通知設定，再啟用提醒。';
    } else {
      noticeMessage = null;
    }
  });

  Future<bool> openReminderSettings() => _perform(() async {
    if (await reminders?.openSettings() != true) {
      throw const FormatException('無法開啟系統設定，請手動到設定允許 FutureMint AI 通知。');
    }
  });

  Future<void> refreshReminderPermission() async {
    if (_disposed || !canWrite || reminders?.supported != true) return;
    if (intentOwner != null && !reminders!.isBoundTo(intentOwner!)) return;
    final binding = reminders!.bindingGeneration;
    try {
      await reminders!.refreshPermission();
      if (_disposed || binding != reminders!.bindingGeneration) return;
      if (reminders!.permission == 'authorized' &&
          noticeMessage == '尚未允許通知；可在此開啟系統通知設定，再啟用提醒。') {
        noticeMessage = null;
      }
      await reminders!.synchronize(subscriptions.items);
    } catch (_) {
      if (_disposed) return;
      noticeMessage = '本機提醒狀態暫時無法更新；App 內仍可查看訂閱。';
    }
    _notifyListeners();
  }

  Future<Map<String, dynamic>?> exportSelf() async {
    Map<String, dynamic>? result;
    await _perform(() async {
      result = await (repository as LaunchRepository).exportSelf();
    });
    return result;
  }

  Future<void> refreshWithFeedback() => reload();

  Future<bool> updateProfile(UserProfile nextProfile) => _perform(() async {
    profile = await repository.updateProfile(nextProfile);
    try {
      await refresh();
    } catch (error) {
      await _handlePartialFailure(error, notice: '設定已儲存，但摘要暫時無法更新；請稍後重新整理。');
    }
    initialized = summariesLoaded;
  }, write: true);

  /// Replaces the current drafts only once new ones have arrived.
  Future<bool> parseCapture(String text, {DateTime? referenceTime}) async {
    if (_blockAiWhenDisabled()) return false;
    return _perform(() async {
      if (hasUnconfirmedDraft) {
        throw const FormatException('請先確認上一筆有沒有存到，再整理新的內容。');
      }
      final result = await repository.parseCapture(
        text,
        referenceTime: referenceTime ?? DateTime.now(),
      );
      if (!isAiEnabled) {
        throw const FormatException('AI 已停用，這次整理的結果沒有保留。');
      }
      lastSavedEvent = null;
      captureResult = result;
    });
  }

  /// Drops a draft that was never saved.
  void discardDraft(String draftId) {
    if (busy || _uncertainKeys.contains('capture-$draftId')) return;
    final remaining = [
      for (final draft in captureResult?.drafts ?? const <CaptureDraft>[])
        if (draft.draftId != draftId) draft,
    ];
    captureResult = remaining.isEmpty ? null : CaptureResult(drafts: remaining);
    _notifyListeners();
  }

  Future<bool> saveDraft(CaptureDraft draft) => _perform(() async {
    final MoneyEvent saved;
    final key = _draftKey(draft);
    _sendingDraft = draft;
    await _rememberIntents();
    try {
      saved = await repository.saveDraft(draft, idempotencyKey: key);
    } catch (error) {
      if (_mayBeStored(key, error)) {
        // Keep exactly what was sent, so the retry repeats the same record.
        // Turning AI off meanwhile may have taken the draft off the page.
        final current = captureResult?.drafts ?? const <CaptureDraft>[];
        final index = current.indexWhere((d) => d.draftId == draft.draftId);
        captureResult = CaptureResult(
          drafts: index < 0
              ? [...current, draft]
              : ([...current]..[index] = draft),
        );
      }
      _sendingDraft = null;
      await _rememberIntents();
      rethrow;
    }
    _uncertainKeys.remove(key);
    _sendingDraft = null;
    lastSavedEvent = saved;
    final remainingDrafts =
        captureResult?.drafts
            .where((item) => item.draftId != draft.draftId)
            .toList() ??
        const <CaptureDraft>[];
    captureResult = remainingDrafts.isEmpty
        ? null
        : CaptureResult(drafts: remainingDrafts);
    await _rememberIntents();
    try {
      await refresh();
    } catch (error) {
      _applyEventLocally(saved.id, saved);
      await _handlePartialFailure(
        error,
        notice: '這筆已保存，但摘要暫時無法更新；請稍後在紀錄頁重新整理。',
      );
    }
  }, write: true);

  Future<bool> updateMoneyEvent(String eventId, CaptureDraft draft) => _perform(
    () async {
      final updated = await repository.updateMoneyEvent(eventId, draft);
      if (lastSavedEvent?.id == eventId) lastSavedEvent = updated;
      lesson = null;
      learningPlan = null;
      try {
        await refresh();
      } catch (error) {
        _applyEventLocally(eventId, updated);
        await _handlePartialFailure(error, notice: '紀錄已更新，但摘要暫時無法更新；請稍後重新整理。');
      }
    },
    write: true,
  );

  Future<bool> deleteMoneyEvent(String eventId) => _perform(() async {
    await repository.deleteMoneyEvent(eventId);
    if (lastSavedEvent?.id == eventId) lastSavedEvent = null;
    lesson = null;
    learningPlan = null;
    try {
      await refresh();
    } catch (error) {
      _applyEventLocally(eventId, null);
      await _handlePartialFailure(error, notice: '紀錄已刪除，但摘要暫時無法更新；請稍後重新整理。');
    }
  });

  Future<void> completeLesson(String selectedOption) async {
    final current = lesson;
    if (current == null) return;
    final controlled =
        current.id.startsWith('catalog-') &&
        current.source == CaptureSource.manual;
    await _run(() async {
      if (!current.options.contains(selectedOption)) {
        throw const FormatException('請從課程提供的選項中選擇。');
      }
      lesson = controlled
          ? Lesson.fromJson({
              ...current.toJson(),
              'selectedOption': selectedOption,
            })
          : await repository.completeLesson(current, selectedOption);
    }, write: !controlled);
  }

  Future<void> loadLesson() async {
    if (lesson != null || busy) return;
    if (!isAiEnabled || !canWrite) {
      if (repository case ControlledEducationRepository controlled) {
        await _run(() async {
          lesson = await controlled.getControlledLesson();
        });
      }
      return;
    }
    await _run(() async {
      lesson = await repository.generateLesson();
    });
  }

  Future<void> loadLearningPlan() async {
    if (!isAiEnabled || !canWrite || learningPlan != null || busy) return;
    await _run(() async {
      learningPlan = await repository.getLearningPlan();
    });
  }

  Future<void> simulateInvestments({
    required int initialAmountMinor,
    required int monthlyContributionMinor,
    required int years,
  }) => _run(() async {
    investmentSimulation = await repository.simulateInvestments(
      initialAmountMinor: initialAmountMinor,
      monthlyContributionMinor: monthlyContributionMinor,
      years: years,
    );
    coachReply = null;
  });

  Future<void> runInvestmentSimulation({
    required int initialAmountMinor,
    required int monthlyContributionMinor,
    required int years,
  }) => simulateInvestments(
    initialAmountMinor: initialAmountMinor,
    monthlyContributionMinor: monthlyContributionMinor,
    years: years,
  );

  Future<bool> askCoach({
    required String topic,
    required String question,
    String style = 'example',
    InvestmentScenarioId? scenarioId,
    int? selectedYear,
  }) async {
    if (_blockAiWhenDisabled()) return false;
    return _perform(() async {
      // An old answer must never sit under a new question.
      coachReply = null;
      coachReply = await repository.askCoach(
        topic: topic,
        question: question,
        style: style,
        scenarioId: scenarioId,
        selectedYear: selectedYear,
      );
    });
  }

  /// The dice question keeps its own answer, apart from the simulation chat.
  Future<bool> askDiceCoach() async {
    final event = practiceDiceEvent;
    if (event == null || _blockAiWhenDisabled()) return false;
    return _perform(() async {
      diceCoachReply = null;
      diceCoachReply = await repository.askCoach(
        topic: 'risk',
        question: event.coachQuestion,
        style: 'example',
      );
    });
  }

  Future<bool> askLearningCoach({
    required String topic,
    required String question,
    String style = 'example',
  }) async {
    if (_blockAiWhenDisabled()) return false;
    return _perform(() async {
      learningCoachReply = null;
      learningCoachReply = await repository.askCoach(
        topic: topic,
        question: question,
        style: style,
      );
    });
  }

  Future<bool> loadFamily() => _perform(() async {
    familyOverview = await repository.getFamilyOverview();
  });

  Future<void> createFamilyInvite() => _run(() async {
    familyOverview = await repository.createFamilyInvite();
  }, write: true);

  Future<void> rotateFamilyInvite() => _run(() async {
    familyOverview = await repository.rotateFamilyInvite();
  }, write: true);

  Future<void> revokeFamilyInvite() => _run(() async {
    familyOverview = await repository.revokeFamilyInvite();
  });

  Future<void> joinFamily(String inviteCode) => _run(() async {
    familyOverview = await repository.joinFamily(inviteCode);
  }, write: true);

  Future<void> leaveFamily() => _run(() async {
    await repository.leaveFamily();
    familyOverview = null;
  });

  Future<void> loadInvestmentLab() => _run(() async {
    investmentLab = await repository.getInvestmentLab();
    final pending = _pendingOrder;
    if (pending != null &&
        investmentLab!.orders.any((o) => o.idempotencyKey == pending.key)) {
      _pendingOrder = null;
      lastOrderKey = pending.key;
      await _persistPendingIntents();
    }
  });

  Future<void> retryPendingOrder() async {
    final intent = _pendingOrder;
    if (intent == null) return;
    await placeInvestmentOrder(
      symbol: intent.symbol,
      side: intent.side,
      quantity: intent.quantity,
    );
  }

  Future<void> placeInvestmentOrder({
    required String symbol,
    required InvestmentOrderSide side,
    required int quantity,
  }) => _run(() async {
    final pending = _pendingOrder;
    if (pending != null &&
        (pending.symbol != symbol ||
            pending.side != side ||
            pending.quantity != quantity)) {
      throw const FormatException('上一筆訂單仍待確認；請先重試原訂單或重新整理。');
    }
    final intent =
        pending ??
        (
          symbol: symbol,
          side: side,
          quantity: quantity,
          key:
              'order-${DateTime.now().microsecondsSinceEpoch}-$symbol-${side.name}',
        );
    _pendingOrder = intent;
    await _persistPendingIntents();
    try {
      investmentLab = await repository.placeInvestmentOrder(
        symbol: symbol,
        side: side,
        quantity: quantity,
        idempotencyKey: intent.key,
      );
      final confirmed = investmentLab!.orders.any(
        (order) =>
            order.idempotencyKey == intent.key &&
            order.symbol == symbol &&
            order.side == side &&
            order.quantity == quantity,
      );
      if (!confirmed) {
        throw const ApiException(
          code: 'invalid_response',
          message: '回覆中沒有這筆訂單，還不能確定是否成立。請重試原訂單，不會重複下單。',
          retryable: true,
        );
      }
      _uncertainKeys.remove(intent.key);
      _pendingOrder = null;
      lastOrderKey = intent.key;
      try {
        await _persistPendingIntents();
      } catch (_) {
        noticeMessage = '訂單已保存，但裝置待確認資訊尚未清除；重新開啟時會先確認原訂單。';
      }
    } catch (error) {
      if (!_mayBeStored(intent.key, error)) {
        _pendingOrder = null;
        await _persistPendingIntents();
      }
      rethrow;
    }
  }, write: true);

  Future<void> rollInvestmentDice() => _run(() async {
    final nextRoll = (practiceDiceEvent?.rollIndex ?? -1) + 1;
    diceCoachReply = null;
    practiceDiceEvent = await repository.rollInvestmentDice(
      rollIndex: nextRoll,
    );
  });

  Future<void> previewFutureSeed({
    required int monthlyContributionMinor,
    required int years,
    required double annualRatePercent,
  }) => _run(() async {
    futureSeedPreview = await repository.previewFutureSeed(
      monthlyContributionMinor: monthlyContributionMinor,
      years: years,
      annualRatePercent: annualRatePercent,
    );
  });

  void setThemeMode(ThemeMode value) {
    _localMode = value;
    themePreference?.save(value).then((saved) {
      if (!saved) {
        noticeMessage = '外觀僅套用於本次使用，請檢查裝置儲存空間。';
        _notifyListeners();
      }
    });
    _notifyListeners();
  }

  Future<bool> updateAiConsent(bool granted) async {
    final update = onAiConsentChanged;
    if (mode != AppMode.authenticated || update == null) return false;
    if (!granted) return _perform(_withdrawAiConsent);
    return _perform(() async {
      if (!canWrite || !aiAvailable || activePolicy?.reviewed == false) {
        throw const FormatException('目前無法啟用 AI。');
      }
      final revision = ++_aiRevision;
      final AiConsentStatus result;
      try {
        result = await update(true);
      } catch (error) {
        // The choice may have been stored without a usable answer.
        final refused = error is ApiException && !_maybeSaved(error);
        if (!refused) await _reloadAiSettings();
        rethrow;
      }
      if (revision != _aiRevision ||
          (activePolicy != null &&
              result.policyVersion != activePolicy!.aiPolicyVersion)) {
        applyAiConsent(const AiConsentStatus.notGranted());
        throw const FormatException('AI 資料用途已變更，請重新確認。');
      }
      // A status read that started before this answer is older than it.
      ++_aiRevision;
      aiConsent = result;
      if (!aiConsent.granted) _clearAiState();
    });
  }

  Future<bool> revokeAiConsent() => updateAiConsent(false);

  Future<bool> deleteAccount(String password) async {
    final delete = onDeleteAccount;
    if (mode != AppMode.authenticated || delete == null) return false;
    final owners = <String>{?intentOwner, ?accountEmail, ?profile?.userId};
    return _perform(() async {
      await delete(password);
      for (final owner in owners) {
        try {
          await AiNoticePrefs.clearForAccount(owner);
        } catch (_) {}
      }
    });
  }

  void applyAiConsent(AiConsentStatus status) {
    aiConsent = status;
    if (!status.granted) _clearAiState();
    _notifyListeners();
  }

  void clearMessages() {
    errorMessage = null;
    noticeMessage = null;
    _notifyListeners();
  }
}
