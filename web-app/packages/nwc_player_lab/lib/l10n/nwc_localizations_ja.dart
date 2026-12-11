// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'nwc_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Japanese (`ja`).
class NwcLocalizationsJa extends NwcLocalizations {
  NwcLocalizationsJa([String locale = 'ja']) : super(locale);

  @override
  String get visibleScoreParts => '表示するパート';

  @override
  String get playbackSettings => '再生設定';

  @override
  String get favoriteSaved => '登録済み';

  @override
  String get favoriteLabel => 'お気に入り';

  @override
  String get menuTop => 'メニューの先頭へ';

  @override
  String get moreControls => '下のメニューを表示';

  @override
  String get exportTitle => 'ファイルの書き出し';

  @override
  String get exportPreviewNotice => '画面プレビュー・ファイルはまだ生成されません。';

  @override
  String get exportFileName => 'ファイル名';

  @override
  String get exportRepeat => '区間を繰り返す';

  @override
  String get exportEndBar => '終了小節';

  @override
  String get exportRepeatCount => '繰り返し回数';

  @override
  String get exportTimes => '回';

  @override
  String get exportRepeatHint => '指定した小節の区間を、指定した回数だけ繰り返して保存します。';

  @override
  String get exportWholeScore => '曲全体・1回';

  @override
  String get exportMp3Help => 'MP3：選択したパートを、現在の音量・テンポ・移調設定で音声として保存します。';

  @override
  String get exportMidiHelp =>
      'MIDI：選択したパートを演奏データとして保存します。音色や音量の聞こえ方は再生アプリによって異なります。';

  @override
  String get exportSaveMp3 => 'MP3で保存';

  @override
  String get exportSaveMidi => 'MIDIで保存';

  @override
  String get exportNameRequired => 'ファイル名を入力してください。';

  @override
  String get exportNameInvalid => 'ファイル名にパスの区切り文字や制御文字は使えません。';

  @override
  String get exportCountInvalid => '1以上の整数を入力してください。';

  @override
  String get exportRangeInvalid => '楽譜の範囲内で開始小節と終了小節を指定してください。';

  @override
  String get exportSelectParts => '書き出すパートを1つ以上選択してください。';

  @override
  String get exportPreviewTitle => '書き出し設定の確認';

  @override
  String get exportPreviewNoFile => '設定のプレビューです。MP3・MIDIファイルはまだ生成されていません。';

  @override
  String get scoreFolder => '楽譜フォルダ';

  @override
  String get chooseScoreFolder => 'フォルダを選択';

  @override
  String get changeScoreFolder => 'フォルダを変更';

  @override
  String get folderBack => '戻る';

  @override
  String get folderRefresh => '一覧を更新';

  @override
  String get folderHelp =>
      'アクセスを許可したフォルダ内のNWC・NWCTXTファイルとサブフォルダだけを表示します。ファイルを移動する必要はありません。';

  @override
  String get folderPermissionHelp =>
      '楽譜のあるフォルダを選び、アクセスを許可してください。\n\nAndroid 11以降では、ダウンロードフォルダ自体やストレージの最上位を選択できません。その場所のファイルは、上の「ファイルを開く」から個別に開けます。サブフォルダも選択できますが、新しくフォルダを作る必要はありません。';

  @override
  String get folderLoading => 'フォルダの一覧を読み込み中…';

  @override
  String get folderEmpty => 'このフォルダにはNWC・NWCTXTファイルもサブフォルダもありません。';

  @override
  String get folderAccessError =>
      'フォルダまたはファイルを読み込めません。アクセス権が取り消されたか、ファイルが移動された可能性があります。フォルダを選び直すか、「ファイルを開く」を使ってください。';

  @override
  String get folderTimeout =>
      'ストレージからの応答に時間がかかっています。接続を確認し、一覧を更新するか「ファイルを開く」を使ってください。';

  @override
  String get exitAppTitle => 'アプリを終了';

  @override
  String get exitAppMessage => 'NWC Playerを終了しますか？';

  @override
  String get cancelExit => 'キャンセル';

  @override
  String get openFile => 'ファイルを開く';

  @override
  String get openNwcFile => 'NWCファイルを開く';

  @override
  String get readingFile => 'ファイルを読み込み中';

  @override
  String get performanceMenu => '演奏メニュー';

  @override
  String get partVolumes => 'パート別の音量';

  @override
  String get pitchAdjustment => '移調（半音単位）';

  @override
  String tonic(String note) {
    return '基準音：$note';
  }

  @override
  String get listenReferenceTone => '基準音を聴く';

  @override
  String get referenceToneHint =>
      '調号を長調として読んだ「ド」です。押している間ピアノ音が鳴ります。楽譜の再生中は使用できません。';

  @override
  String get originalPitch => '元の調に戻す';

  @override
  String get pitchHelp => '調号の区間ごとに楽譜と再生音を移調します。\n元のファイルは変更されません。';

  @override
  String fromBar(int bar) {
    return '第$bar小節から';
  }

  @override
  String barRange(int from, int to) {
    return '第$from～$to小節';
  }

  @override
  String get lowerPitch => '半音下げる';

  @override
  String get raisePitch => '半音上げる';

  @override
  String get playback => '再生';

  @override
  String get startBar => '開始小節';

  @override
  String get previousBar => '前の小節';

  @override
  String get nextBar => '次の小節';

  @override
  String get barUnit => '小節';

  @override
  String get lowerBpm => 'テンポを下げる';

  @override
  String get raiseBpm => 'テンポを上げる';

  @override
  String get originalSpeed => '元に戻す';

  @override
  String get pause => '一時停止';

  @override
  String get resume => '再開';

  @override
  String get stop => '停止';

  @override
  String get playSelected => '選択パートを再生';

  @override
  String get playAll => '全パートを再生';

  @override
  String get repeatSection => '区間リピート';

  @override
  String get start => '開始';

  @override
  String get end => '終了';

  @override
  String get playLoop => '区間を再生';

  @override
  String get score => '楽譜';

  @override
  String get scoreSize => '楽譜のサイズ';

  @override
  String get zoomOut => '縮小';

  @override
  String get zoomIn => '拡大';

  @override
  String get landscape => '横画面';

  @override
  String get closeLandscape => '横画面を閉じる';

  @override
  String get followScore => '自動追従';

  @override
  String get selectParts => '表示するパートを選択';

  @override
  String get scrollMenu => 'スクロールして他の設定を表示';

  @override
  String playingBar(String bar) {
    return '再生中の小節：$bar';
  }

  @override
  String get addFavorite => 'お気に入りに追加';

  @override
  String get removeFavorite => 'お気に入りから削除';

  @override
  String get favorites => 'お気に入り';

  @override
  String favoriteCount(int count) {
    return '$count件';
  }

  @override
  String get favoritesEmpty => 'まだ楽譜が登録されていません。';

  @override
  String get favoritesHint => '楽譜を開き、画面上部の☆をタップして登録してください。';

  @override
  String get appInformation => 'アプリ情報・プライバシー';

  @override
  String installedVersion(String version, String build) {
    return 'バージョン：$version（ビルド $build）';
  }

  @override
  String get versionLoading => 'バージョンを確認中…';

  @override
  String get versionUnavailable => 'バージョン情報を取得できません';

  @override
  String get playAction => '再生';

  @override
  String get unlockPro => 'Proを購入';

  @override
  String get lockedControl => 'Proでロック解除';

  @override
  String get exitPlayer => 'プレイヤーを閉じる';

  @override
  String get favoriteTooLarge => '2 MBを超えるファイルはお気に入りに保存できません。';

  @override
  String get playbackFinished => '再生が終了しました';

  @override
  String get preparingPlayback => '再生を準備中';

  @override
  String get playing => '再生中';

  @override
  String get resumedPlayback => '再生を再開しました';

  @override
  String get stoppedPlayback => '停止しました';

  @override
  String get preparingLoop => 'リピート再生を準備中';

  @override
  String loopStatus(int from, int to) {
    return '第$from～$to小節をリピート中';
  }

  @override
  String loopTitle(String name, int from, int to) {
    return '$name・第$from～$to小節をリピート';
  }

  @override
  String playbackProgress(String status, int bar, int bpm) {
    return '$status・第$bar小節・$bpm BPM';
  }

  @override
  String realtimeError(String error) {
    return '再生エラー：$error';
  }

  @override
  String readFailed(String error) {
    return 'ファイルを開けませんでした：$error';
  }

  @override
  String favoriteFailed(String error) {
    return 'お気に入りを開けませんでした：$error';
  }

  @override
  String playbackFailed(String error) {
    return '再生できませんでした：$error';
  }

  @override
  String loopFailed(String error) {
    return 'リピート再生できませんでした：$error';
  }

  @override
  String get unexpectedError => '操作を完了できませんでした。ファイルと端末の状態を確認して、もう一度お試しください。';

  @override
  String get invalidNwcString => 'NWCテキストが正しくありません。';

  @override
  String get emptyOrLargeScore => '楽譜が空か、20 MBを超えています。';

  @override
  String get corruptCompressedScore =>
      '圧縮された楽譜が破損しているか、展開後のサイズが20 MBを超えます。元のファイルを確認してください。';

  @override
  String get scoreTooLarge => '20 MB以下のNWC・NWCTXT楽譜を選択してください。';

  @override
  String get invalidScore => 'NWC・NWCTXT形式の楽譜ではないか、ファイルが破損しています。';

  @override
  String get legacyScore =>
      '旧形式のNWCバイナリ（1.75/2.5）は直接開けません。NoteWorthy Composer 2.75で開いて保存し直すか、NWCTXTとして書き出してください。';

  @override
  String unsupportedTimeSignature(String signature) {
    return '対応していない拍子：$signature';
  }

  @override
  String get chooseScoreFile => '対応していないファイル形式です。NWC・NWCTXTの楽譜ファイルを選択してください。';

  @override
  String get unreadableFile => 'ファイルを読み込めないか、サイズが大きすぎます。';

  @override
  String get unsupportedParts => '対応していないパート構成です（1～16パートに対応）。';

  @override
  String get proInfoFailed => '購入情報を取得できませんでした。';

  @override
  String get proBillingUnavailable => 'Google Playの購入機能を利用できません。';

  @override
  String get proConnectionError => 'Google Playへの接続を確認してください。';

  @override
  String get proInternetRequired => 'インターネットに接続して、Proの購入状態を再確認してください。';

  @override
  String get proConfirmFailed => '購入を確認できませんでした。もう一度購入を復元してください。';

  @override
  String get proStartFailed => 'Google Playでの購入を開始できませんでした。';

  @override
  String get proWindowFailed => '購入画面を開けませんでした。';

  @override
  String get proRestoring => '購入情報を確認中です。';

  @override
  String get proRestoreFailed => '購入を復元できませんでした。';

  @override
  String get proPending => 'お支払いの完了を待っています。';

  @override
  String get proIncomplete => '購入は完了しませんでした。';

  @override
  String get proUnlocked => 'Pro機能のロックを解除しました。';

  @override
  String get proInvalid => '有効なProの購入を確認できませんでした。';

  @override
  String get proOffline => 'オフライン利用可能期間中はProを使えます。';

  @override
  String get proServerUnavailable => '購入確認サーバーに接続できませんでした。';

  @override
  String get proRevoked => 'Proの購入が取り消されたか、払い戻されました。Pro機能はロックされました。';

  @override
  String get proDescription =>
      '楽譜の表示、基本再生、お気に入り、楽譜の拡大・縮小、横画面、楽譜の自動追従は無料です。Proでは、再生パートの選択・音量調整、移調、区間リピート、再生設定、表示パートの選択、MP3・MIDI書き出しを利用できます。';

  @override
  String get proTerms =>
      '買い切り型の購入です。最後の購入確認から最大7日間はオフラインでProを使えます。その後はインターネットへの接続が必要です。';

  @override
  String get proNotConfigured => '購入確認サーバーがまだ設定されていないため、購入できません。';

  @override
  String buyPro(String price) {
    return 'Proを買い切りで解除・$price';
  }

  @override
  String get proProductUnavailable =>
      'このアカウントと端末で購入できるPro商品をGoogle Playから取得できませんでした。商品情報を更新してお試しください。';

  @override
  String get proProductLoading => 'Google PlayでProの商品と価格を確認中…';

  @override
  String get proProductTimeout =>
      'Google Playの商品情報の取得に時間がかかっています。接続を確認して、もう一度お試しください。';

  @override
  String get proRefreshProduct => '商品情報を更新';

  @override
  String get restorePurchases => '購入を復元';

  @override
  String get reviewAccess => '審査用アクセス';

  @override
  String get reviewDescription =>
      '許可されたアプリ審査専用です。Play Consoleに記載されたアクセスコードを入力してください。購入やアカウントは不要です。起動のたびにコードを確認するため、インターネット接続が必要です。同じPro機能が有効になりますが、購入は発生しません。';

  @override
  String get reviewCode => '審査用アクセスコード';

  @override
  String get reviewActivate => '審査用アクセスを有効にする';

  @override
  String get reviewChecking => 'コードを確認中…';

  @override
  String get reviewActive => '審査用アクセスが有効です。購入せずにすべてのPro機能を利用できます。';

  @override
  String get reviewInvalid => 'この審査用アクセスコードは無効か、使用を停止されています。';

  @override
  String get reviewUnavailable =>
      '審査用アクセスを確認できませんでした。インターネット接続を確認して、もう一度お試しください。審査用サーバーの設定も必要です。';

  @override
  String get reviewReconnect => 'インターネットに接続して、審査用アクセスを再確認してください。';

  @override
  String get reviewEnd => 'この端末の審査用アクセスを終了';

  @override
  String get privacySummary =>
      '楽譜は端末内でのみ処理されます。Proの購入時には、購入トークン、商品ID、アプリIDを確認サーバーへ送信します。審査用アクセスを利用する場合、コードを端末内に安全に保存し、同じサーバーへ送信して確認します。\n\n対応形式：NWC 2.75 / NWCTXT。旧形式のNWC 1.75/2.5バイナリは、PCのバージョン2.75で保存し直すか、NWCTXTとして書き出してください。';

  @override
  String get copyPrivacyUrl => '下のアドレスをコピーしてブラウザで開いてください。';

  @override
  String get openPrivacy => 'プライバシーポリシーを開く';

  @override
  String get privacyNotConfigured => '審査用ビルド：公開プライバシーポリシーのURLは未設定です。';

  @override
  String get openLicenses => 'オープンソース・フォントのライセンス';

  @override
  String get exportAudioNotice =>
      '選択したパートだけを、現在のテンポ・移調・パート別音量で書き出します。ファイルの作成中は再生が停止します。';

  @override
  String get exportMidiNotice =>
      '選択したパートの演奏タイミング・音高・音量設定を書き出します。MIDIには音声サンプルが含まれないため、音色は再生アプリによって異なります。';

  @override
  String get exportReady => 'ファイルの準備ができました';

  @override
  String get exportGenerating => 'ファイルを作成中…';

  @override
  String get exportKeepOpen => 'ファイルの作成中はアプリを開いたままにしてください。下のボタンでキャンセルできます。';

  @override
  String get exportFailed => 'ファイルを作成できませんでした。区間を短くして、もう一度お試しください。';

  @override
  String get exportTooLarge => '書き出すデータが大きすぎます。区間を短くするか、繰り返し回数を減らしてください。';

  @override
  String get exportNativeSave => '保存先を選んで保存';

  @override
  String get exportNativeSaving => '保存中…';

  @override
  String get exportNativeSaved => '保存済み';

  @override
  String get exportNativeHelp =>
      'Androidの保存画面で、ダウンロードなどの保存先を選んでください。同名のファイルがある場合は、上書きせずに番号が追加されます。';

  @override
  String get exportNativeDone => 'ファイルを保存しました。「閉じる」を押すとプレイヤーに戻ります。';

  @override
  String get exportNativeFailed =>
      '保存できませんでした。空き容量を確認し、利用可能な保存先を選んで、もう一度お試しください。';

  @override
  String get updateAction => '更新';

  @override
  String get updateAvailable => '新しいバージョンがあります。Google Playで更新';

  @override
  String get updateStoreFailed =>
      'Google Playを開けませんでした。Play ストアでNWC Playerを検索してください。';

  @override
  String get close => '閉じる';
}
