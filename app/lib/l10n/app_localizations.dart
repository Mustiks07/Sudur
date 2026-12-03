import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_kk.dart';
import 'app_localizations_ru.dart';
import 'app_localizations_uz.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('kk'),
    Locale('ru'),
    Locale('uz'),
  ];

  /// No description provided for @appName.
  ///
  /// In en, this message translates to:
  /// **'Sudur'**
  String get appName;

  /// No description provided for @today.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get today;

  /// No description provided for @mushaf.
  ///
  /// In en, this message translates to:
  /// **'Mushaf'**
  String get mushaf;

  /// No description provided for @learnToRead.
  ///
  /// In en, this message translates to:
  /// **'Learn to read'**
  String get learnToRead;

  /// No description provided for @progress.
  ///
  /// In en, this message translates to:
  /// **'Progress'**
  String get progress;

  /// No description provided for @more.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get more;

  /// No description provided for @sectionComingSoon.
  ///
  /// In en, this message translates to:
  /// **'This section is being prepared'**
  String get sectionComingSoon;

  /// No description provided for @prototypeTitle.
  ///
  /// In en, this message translates to:
  /// **'Surah 78 prototype'**
  String get prototypeTitle;

  /// No description provided for @prototypePreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing the verified model, Mushaf pages, and fonts'**
  String get prototypePreparing;

  /// No description provided for @prototypeDownloadProgress.
  ///
  /// In en, this message translates to:
  /// **'Downloading {resource}: {percent}%'**
  String prototypeDownloadProgress(String resource, int percent);

  /// No description provided for @prototypeRetry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get prototypeRetry;

  /// No description provided for @prototypeError.
  ///
  /// In en, this message translates to:
  /// **'The prototype could not be prepared. Check the connection and try again.'**
  String get prototypeError;

  /// No description provided for @prototypeModelSmall.
  ///
  /// In en, this message translates to:
  /// **'Small model'**
  String get prototypeModelSmall;

  /// No description provided for @prototypeModelTiny.
  ///
  /// In en, this message translates to:
  /// **'Tiny model'**
  String get prototypeModelTiny;

  /// No description provided for @prototypePhoneTest.
  ///
  /// In en, this message translates to:
  /// **'Phone test'**
  String get prototypePhoneTest;

  /// No description provided for @prototypePhoneTesting.
  ///
  /// In en, this message translates to:
  /// **'Testing…'**
  String get prototypePhoneTesting;

  /// No description provided for @prototypePhoneResult.
  ///
  /// In en, this message translates to:
  /// **'Speed ratio: {ratio}; decode: {decodeMs} ms'**
  String prototypePhoneResult(String ratio, int decodeMs);

  /// No description provided for @prototypeChooseWav.
  ///
  /// In en, this message translates to:
  /// **'Choose WAV'**
  String get prototypeChooseWav;

  /// No description provided for @prototypeUseMicrophone.
  ///
  /// In en, this message translates to:
  /// **'Use microphone'**
  String get prototypeUseMicrophone;

  /// No description provided for @prototypeWavSelected.
  ///
  /// In en, this message translates to:
  /// **'Measurement input: {fileName}'**
  String prototypeWavSelected(String fileName);

  /// No description provided for @prototypeStart.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get prototypeStart;

  /// No description provided for @prototypePause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get prototypePause;

  /// No description provided for @prototypeResume.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get prototypeResume;

  /// No description provided for @prototypeStop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get prototypeStop;

  /// No description provided for @prototypeHint.
  ///
  /// In en, this message translates to:
  /// **'Hint'**
  String get prototypeHint;

  /// No description provided for @prototypeShareLog.
  ///
  /// In en, this message translates to:
  /// **'Share log'**
  String get prototypeShareLog;

  /// No description provided for @prototypeFinishReadingFirst.
  ///
  /// In en, this message translates to:
  /// **'Finish reading first'**
  String get prototypeFinishReadingFirst;

  /// No description provided for @prototypeMockNotice.
  ///
  /// In en, this message translates to:
  /// **'Audio is processed only on this phone and is not saved. Android will request microphone access after you tap Start.'**
  String get prototypeMockNotice;

  /// No description provided for @mushafAyahSemantics.
  ///
  /// In en, this message translates to:
  /// **'Surah {surah}, ayah {ayah}. {text}'**
  String mushafAyahSemantics(int surah, int ayah, String text);

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get retry;

  /// No description provided for @loadError.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get loadError;

  /// No description provided for @networkError.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get networkError;

  /// No description provided for @startTitle.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get startTitle;

  /// No description provided for @chooseLanguage.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get chooseLanguage;

  /// No description provided for @languageRussian.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get languageRussian;

  /// No description provided for @languageKazakh.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get languageKazakh;

  /// No description provided for @languageUzbek.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get languageUzbek;

  /// No description provided for @languageEnglish.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get languageEnglish;

  /// No description provided for @choosePath.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get choosePath;

  /// No description provided for @pathLearnReading.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get pathLearnReading;

  /// No description provided for @pathMemorize.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get pathMemorize;

  /// No description provided for @pathRestore.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get pathRestore;

  /// No description provided for @chooseFamiliarSurahs.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get chooseFamiliarSurahs;

  /// No description provided for @searchSurah.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get searchSurah;

  /// No description provided for @surahNumber.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод] {number}'**
  String surahNumber(Object number);

  /// No description provided for @skip.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get skip;

  /// No description provided for @continueAction.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get continueAction;

  /// No description provided for @chooseDailyTime.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get chooseDailyTime;

  /// No description provided for @minutesCount.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод] {count}'**
  String minutesCount(Object count);

  /// No description provided for @customTime.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get customTime;

  /// No description provided for @minutes.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get minutes;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get cancel;

  /// No description provided for @modelTitle.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get modelTitle;

  /// No description provided for @downloadModel.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get downloadModel;

  /// No description provided for @downloadLater.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get downloadLater;

  /// No description provided for @modelDownloading.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get modelDownloading;

  /// No description provided for @chooseStartPoint.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get chooseStartPoint;

  /// No description provided for @startFirstSurah.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get startFirstSurah;

  /// No description provided for @startShortSurahs.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get startShortSurahs;

  /// No description provided for @knowLetters.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get knowLetters;

  /// No description provided for @lettersNo.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get lettersNo;

  /// No description provided for @lettersALittle.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get lettersALittle;

  /// No description provided for @todayAroundMinutes.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод] {minutes}'**
  String todayAroundMinutes(Object minutes);

  /// No description provided for @todayFirstDay.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get todayFirstDay;

  /// No description provided for @todayNormal.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get todayNormal;

  /// No description provided for @todayReturning.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get todayReturning;

  /// No description provided for @todayCompleted.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get todayCompleted;

  /// No description provided for @todayFreeLimit.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get todayFreeLimit;

  /// No description provided for @todayModelMissing.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get todayModelMissing;

  /// No description provided for @stepDiagnostic.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get stepDiagnostic;

  /// No description provided for @stepPassage.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get stepPassage;

  /// No description provided for @stepSurah.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод] {number}'**
  String stepSurah(Object number);

  /// No description provided for @stepHardSpot.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get stepHardSpot;

  /// No description provided for @stepLesson.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get stepLesson;

  /// No description provided for @stepSkill.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get stepSkill;

  /// No description provided for @reasonReturnDiagnosis.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reasonReturnDiagnosis;

  /// No description provided for @reasonYesterdayNew.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reasonYesterdayNew;

  /// No description provided for @reasonYesterdayError.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reasonYesterdayError;

  /// No description provided for @reasonRecentDue.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reasonRecentDue;

  /// No description provided for @reasonLongUnchecked.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reasonLongUnchecked;

  /// No description provided for @reasonNewMaterial.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reasonNewMaterial;

  /// No description provided for @reasonCourseLesson.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reasonCourseLesson;

  /// No description provided for @reasonSkillDue.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reasonSkillDue;

  /// No description provided for @reasonUserAdded.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reasonUserAdded;

  /// No description provided for @selfCheck.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get selfCheck;

  /// No description provided for @startAction.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get startAction;

  /// No description provided for @skipTodayTitle.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get skipTodayTitle;

  /// No description provided for @skipTodayBody.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get skipTodayBody;

  /// No description provided for @skipToday.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get skipToday;

  /// No description provided for @dayDone.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get dayDone;

  /// No description provided for @reviewMore.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reviewMore;

  /// No description provided for @activities.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get activities;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get language;

  /// No description provided for @downloads.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get downloads;

  /// No description provided for @myData.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get myData;

  /// No description provided for @subscription.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get subscription;

  /// No description provided for @reminders.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reminders;

  /// No description provided for @improveChecking.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get improveChecking;

  /// No description provided for @reportProblem.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reportProblem;

  /// No description provided for @comingSoon.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get comingSoon;

  /// No description provided for @aboutApp.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get aboutApp;

  /// No description provided for @sourcesLicenses.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get sourcesLicenses;

  /// No description provided for @dailyTime.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get dailyTime;

  /// No description provided for @strictMode.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get strictMode;

  /// No description provided for @showFirstWord.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get showFirstWord;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get save;

  /// No description provided for @noModels.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get noModels;

  /// No description provided for @speechModel.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get speechModel;

  /// No description provided for @megabytes.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод] {value}'**
  String megabytes(Object value);

  /// No description provided for @deleteAction.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get deleteAction;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get close;

  /// No description provided for @exportData.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get exportData;

  /// No description provided for @importData.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get importData;

  /// No description provided for @deleteAllData.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get deleteAllData;

  /// No description provided for @deleteAllDataWarning.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get deleteAllDataWarning;

  /// No description provided for @back.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get back;

  /// No description provided for @readingDone.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get readingDone;

  /// No description provided for @readingRangeUnavailable.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get readingRangeUnavailable;

  /// No description provided for @stepComingSoon.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get stepComingSoon;

  /// No description provided for @todaySummary.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод] {count}'**
  String todaySummary(int count);

  /// No description provided for @readPreparing.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get readPreparing;

  /// No description provided for @readReady.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get readReady;

  /// No description provided for @readModeSupported.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get readModeSupported;

  /// No description provided for @readModeRecall.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get readModeRecall;

  /// No description provided for @readModeTest.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get readModeTest;

  /// No description provided for @readStart.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get readStart;

  /// No description provided for @readHint.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get readHint;

  /// No description provided for @readPause.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get readPause;

  /// No description provided for @readResume.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get readResume;

  /// No description provided for @readFinish.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get readFinish;

  /// No description provided for @readPaused.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get readPaused;

  /// No description provided for @readMicDenied.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get readMicDenied;

  /// No description provided for @readWithoutMic.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get readWithoutMic;

  /// No description provided for @readModelMissing.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get readModelMissing;

  /// No description provided for @readDownload.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get readDownload;

  /// No description provided for @readWithoutVoice.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get readWithoutVoice;

  /// No description provided for @readDeviceTooSlow.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get readDeviceTooSlow;

  /// No description provided for @readFailed.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get readFailed;

  /// No description provided for @readUnlock.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get readUnlock;

  /// No description provided for @readStrictAgain.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get readStrictAgain;

  /// No description provided for @readOfferHint.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get readOfferHint;

  /// No description provided for @readChecksNotice.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get readChecksNotice;

  /// No description provided for @readTitle.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод] {surah} {from} {to}'**
  String readTitle(int surah, int from, int to);

  /// No description provided for @readShowFirstWord.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get readShowFirstWord;

  /// No description provided for @readStrict.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get readStrict;

  /// No description provided for @readTextView.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get readTextView;

  /// No description provided for @readSaving.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get readSaving;

  /// No description provided for @reviewTitle.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reviewTitle;

  /// No description provided for @reviewClean.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reviewClean;

  /// No description provided for @reviewNotRated.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reviewNotRated;

  /// No description provided for @reviewIndependent.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод] {count}'**
  String reviewIndependent(int count);

  /// No description provided for @reviewWithHints.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод] {count}'**
  String reviewWithHints(int count);

  /// No description provided for @reviewErrors.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод] {count}'**
  String reviewErrors(int count);

  /// No description provided for @reviewUnverified.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод] {count}'**
  String reviewUnverified(int count);

  /// No description provided for @reviewFilterAll.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reviewFilterAll;

  /// No description provided for @reviewFilterErrors.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reviewFilterErrors;

  /// No description provided for @reviewFilterCorrections.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reviewFilterCorrections;

  /// No description provided for @reviewFilterUnverified.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reviewFilterUnverified;

  /// No description provided for @reviewKindOmission.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reviewKindOmission;

  /// No description provided for @reviewKindSubstitution.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reviewKindSubstitution;

  /// No description provided for @reviewKindInsertion.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reviewKindInsertion;

  /// No description provided for @reviewKindJump.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reviewKindJump;

  /// No description provided for @reviewKindRepetition.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reviewKindRepetition;

  /// No description provided for @reviewKindHesitation.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reviewKindHesitation;

  /// No description provided for @reviewStatePreliminary.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reviewStatePreliminary;

  /// No description provided for @reviewStateConfirmed.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reviewStateConfirmed;

  /// No description provided for @reviewStateCorrected.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reviewStateCorrected;

  /// No description provided for @reviewStateUnverified.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reviewStateUnverified;

  /// No description provided for @reviewStateDisputed.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reviewStateDisputed;

  /// No description provided for @reviewListenSelf.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reviewListenSelf;

  /// No description provided for @reviewListenReciter.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reviewListenReciter;

  /// No description provided for @reviewDispute.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reviewDispute;

  /// No description provided for @reviewPractice.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reviewPractice;

  /// No description provided for @reviewNext.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reviewNext;

  /// No description provided for @reviewAudioSoon.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reviewAudioSoon;

  /// No description provided for @reviewNoEvents.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reviewNoEvents;

  /// No description provided for @selfTitle.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get selfTitle;

  /// No description provided for @selfPrompt.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод] {surah} {from} {to}'**
  String selfPrompt(int surah, int from, int to);

  /// No description provided for @selfDone.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get selfDone;

  /// No description provided for @selfHowWasIt.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get selfHowWasIt;

  /// No description provided for @selfRemembered.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get selfRemembered;

  /// No description provided for @selfDifficulty.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get selfDifficulty;

  /// No description provided for @selfForgot.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get selfForgot;

  /// No description provided for @exerciseTitle.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get exerciseTitle;

  /// No description provided for @exerciseProgress.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод] {step} {total}'**
  String exerciseProgress(int step, int total);

  /// No description provided for @exerciseClosed.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get exerciseClosed;

  /// No description provided for @exerciseAgain.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get exerciseAgain;

  /// No description provided for @exerciseUnverifiedPairs.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get exerciseUnverifiedPairs;

  /// No description provided for @exerciseHardPassage.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get exerciseHardPassage;

  /// No description provided for @exerciseTransition.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get exerciseTransition;

  /// No description provided for @exerciseStartInMiddle.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get exerciseStartInMiddle;

  /// No description provided for @exerciseFadingHelp.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get exerciseFadingHelp;

  /// No description provided for @exerciseSimilar.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get exerciseSimilar;

  /// No description provided for @exerciseReread.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get exerciseReread;

  /// No description provided for @learnTitle.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get learnTitle;

  /// No description provided for @learnListen.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get learnListen;

  /// No description provided for @learnListenUnavailable.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get learnListenUnavailable;

  /// No description provided for @learnSkipListening.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get learnSkipListening;

  /// No description provided for @learnSupported.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get learnSupported;

  /// No description provided for @learnRecall.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get learnRecall;

  /// No description provided for @learnTest.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get learnTest;

  /// No description provided for @learnJunction.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get learnJunction;

  /// No description provided for @learnCombined.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get learnCombined;

  /// No description provided for @learnLearned.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get learnLearned;

  /// No description provided for @courseAvailable.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод] {count}'**
  String courseAvailable(int count);

  /// No description provided for @courseStage.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод] {stage}'**
  String courseStage(int stage);

  /// No description provided for @courseSoon.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get courseSoon;

  /// No description provided for @coursePaid.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get coursePaid;

  /// No description provided for @courseTajweed.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get courseTajweed;

  /// No description provided for @tajweedSoon.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get tajweedSoon;

  /// No description provided for @lessonRight.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get lessonRight;

  /// No description provided for @lessonWrong.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get lessonWrong;

  /// No description provided for @lessonGotIt.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get lessonGotIt;

  /// No description provided for @lessonNotQuite.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get lessonNotQuite;

  /// No description provided for @lessonRepeatCompare.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get lessonRepeatCompare;

  /// No description provided for @lessonAudioSoon.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get lessonAudioSoon;

  /// No description provided for @lessonPassed.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get lessonPassed;

  /// No description provided for @lessonFailed.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get lessonFailed;

  /// No description provided for @lessonRepeat.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get lessonRepeat;

  /// No description provided for @lessonQuizScore.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод] {percent}'**
  String lessonQuizScore(int percent);

  /// No description provided for @lessonOption.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод] {number}'**
  String lessonOption(int number);

  /// No description provided for @lessonBuild.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get lessonBuild;

  /// No description provided for @lessonFindRule.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get lessonFindRule;

  /// No description provided for @memoryNotStarted.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get memoryNotStarted;

  /// No description provided for @memoryIntroduced.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get memoryIntroduced;

  /// No description provided for @memoryWithHelp.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get memoryWithHelp;

  /// No description provided for @memoryIndependent.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get memoryIndependent;

  /// No description provided for @memoryConfirmed.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get memoryConfirmed;

  /// No description provided for @memoryStale.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get memoryStale;

  /// No description provided for @memoryHardSpot.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get memoryHardSpot;

  /// No description provided for @progressLastCheck.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод] {date} {method}'**
  String progressLastCheck(String date, String method);

  /// No description provided for @methodVoice.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get methodVoice;

  /// No description provided for @methodSelf.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get methodSelf;

  /// No description provided for @methodListener.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get methodListener;

  /// No description provided for @progressHints.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод] {count}'**
  String progressHints(int count);

  /// No description provided for @progressHardSpots.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод] {count}'**
  String progressHardSpots(int count);

  /// No description provided for @progressRepeatNow.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get progressRepeatNow;

  /// No description provided for @reminderText.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String reminderText(int minutes);

  /// No description provided for @reminderAdd.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reminderAdd;

  /// No description provided for @remindersOff.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get remindersOff;

  /// No description provided for @reportExplain.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reportExplain;

  /// No description provided for @reportAttach.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reportAttach;

  /// No description provided for @reportAttachNote.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reportAttachNote;

  /// No description provided for @reportSend.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reportSend;

  /// No description provided for @remindersBlocked.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get remindersBlocked;

  /// No description provided for @listenRepeats.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get listenRepeats;

  /// No description provided for @supportedRepeats.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get supportedRepeats;

  /// No description provided for @readOpenSettings.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get readOpenSettings;

  /// No description provided for @reviewShare.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reviewShare;

  /// No description provided for @reviewShareText.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод] {surah} {from} {to} {independent} {hints} {errors} {unverified}'**
  String reviewShareText(
    int surah,
    int from,
    int to,
    int independent,
    int hints,
    int errors,
    int unverified,
  );

  /// No description provided for @measurementMode.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get measurementMode;

  /// No description provided for @todayNothingDue.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get todayNothingDue;

  /// No description provided for @restoreData.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get restoreData;

  /// No description provided for @readPausedBackground.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get readPausedBackground;

  /// No description provided for @reviewListenNotHere.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reviewListenNotHere;

  /// No description provided for @selfSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get selfSaveFailed;

  /// No description provided for @exerciseSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get exerciseSaveFailed;

  /// No description provided for @learnSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get learnSaveFailed;

  /// No description provided for @skillReviewTitle.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get skillReviewTitle;

  /// No description provided for @skillReviewPrompt.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get skillReviewPrompt;

  /// No description provided for @courseDemoOnly.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get courseDemoOnly;

  /// No description provided for @remindersFailing.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get remindersFailing;

  /// No description provided for @reportNoAddress.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reportNoAddress;

  /// No description provided for @reportText.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get reportText;

  /// No description provided for @readExperimentLabel.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get readExperimentLabel;

  /// No description provided for @readChecksNotEvaluated.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get readChecksNotEvaluated;

  /// No description provided for @prototypeStrict.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get prototypeStrict;

  /// No description provided for @checkOmission.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get checkOmission;

  /// No description provided for @checkSubstitution.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get checkSubstitution;

  /// No description provided for @checkInsertion.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get checkInsertion;

  /// No description provided for @checkJump.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get checkJump;

  /// No description provided for @checkRepetition.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get checkRepetition;

  /// No description provided for @checkHesitation.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get checkHesitation;

  /// No description provided for @checkPreliminary.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get checkPreliminary;

  /// No description provided for @checkConfirmed.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get checkConfirmed;

  /// No description provided for @checkCorrected.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get checkCorrected;

  /// No description provided for @checkUnverified.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get checkUnverified;

  /// No description provided for @checkDisputed.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get checkDisputed;

  /// No description provided for @prototypeCheckTexts.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод] {expected} {heard}'**
  String prototypeCheckTexts(String expected, String heard);

  /// Screen reader label of an ayah whose words are hidden (ЭЧ-01): the text is not read out.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод] {surah} {ayah}'**
  String mushafAyahHiddenSemantics(int surah, int ayah);

  /// No description provided for @readContinueFromStop.
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод]'**
  String get readContinueFromStop;

  /// Reminders are scheduled only this many days ahead and renewed when the app is opened (review N39.1).
  ///
  /// In en, this message translates to:
  /// **'[Нужен перевод] {days}'**
  String remindersValidFor(int days);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'kk', 'ru', 'uz'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'kk':
      return AppLocalizationsKk();
    case 'ru':
      return AppLocalizationsRu();
    case 'uz':
      return AppLocalizationsUz();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
