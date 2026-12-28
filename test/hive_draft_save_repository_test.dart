import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:rxdart/rxdart.dart';
import 'package:ziggle/app/modules/core/domain/enums/api_channel.dart';
import 'package:ziggle/app/modules/core/domain/enums/language.dart';
import 'package:ziggle/app/modules/core/domain/repositories/api_channel_repository.dart';
import 'package:ziggle/app/modules/notices/data/models/notice_write_draft_model.dart';
import 'package:ziggle/app/modules/notices/data/repositories/hive_draft_save_repository.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_write_draft_entity.dart';
import 'package:ziggle/app/modules/user/domain/entities/user_entity.dart';
import 'package:ziggle/app/modules/user/domain/repositories/user_repository.dart';
import 'package:ziggle/hive/hive_registrar.g.dart';

class _UserRepo extends Fake implements UserRepository {
  final subject = BehaviorSubject<UserEntity?>.seeded(null);

  @override
  Stream<UserEntity?> get me => subject.stream;

  Future<void> dispose() => subject.close();
}

class _ChannelRepo implements ApiChannelRepository {
  _ChannelRepo([ApiChannel initial = ApiChannel.production])
    : subject = BehaviorSubject<ApiChannel>.seeded(initial);

  final BehaviorSubject<ApiChannel> subject;

  @override
  Stream<ApiChannel> get channel => subject.stream;

  @override
  void setChannel(ApiChannel channel) => subject.add(channel);

  @override
  ApiChannel toggleChannel() {
    final next = subject.value.oppose;
    subject.add(next);
    return next;
  }

  @override
  String get ziggleBaseUrl => subject.value.ziggleBaseUrl;

  Future<void> dispose() => subject.close();
}

UserEntity _user(String uuid, {DateTime? consent}) => UserEntity(
  uuid: uuid,
  name: 'User $uuid',
  email: '$uuid@example.invalid',
  studentId: null,
  consent: consent ?? DateTime(2026),
);

NoticeWriteDraftEntity _draft(String title) => NoticeWriteDraftEntity(
  titles: {Language.ko: title},
  bodies: {Language.ko: '<p>$title body</p>'},
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late _UserRepo userRepo;
  late _ChannelRepo channelRepo;
  late HiveDraftSaveRepository draftRepo;

  setUpAll(() {
    Hive.registerAdapters();
  });

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ziggle_draft_r9_');
    Hive.init(dir.path);
    userRepo = _UserRepo();
    channelRepo = _ChannelRepo(ApiChannel.production);
    draftRepo = HiveDraftSaveRepository(userRepo, channelRepo);
    await draftRepo.init();
  });

  tearDown(() async {
    await HiveDraftSaveRepository.dispose(draftRepo);
    await userRepo.dispose();
    await channelRepo.dispose();
    await Hive.close();
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  });

  test(
    'account A draft is inaccessible after logout and to account B, while A retains its own draft',
    () async {
      userRepo.subject.add(_user('user-a'));
      await pumpEventQueue();
      await draftRepo.saveDraft(_draft('A 비공개 초안'));
      expect((await draftRepo.getDraft())?.titles[Language.ko], 'A 비공개 초안');

      // Logout -> no draft visible, saving fails cleanly.
      userRepo.subject.add(null);
      await pumpEventQueue();
      expect(await draftRepo.getDraft(), isNull);
      await expectLater(draftRepo.saveDraft(_draft('무소유')), throwsStateError);

      // Account B logs in -> cannot see Account A's draft.
      userRepo.subject.add(_user('user-b'));
      await pumpEventQueue();
      expect(await draftRepo.getDraft(), isNull);

      // Account B saves its own draft.
      await draftRepo.saveDraft(_draft('B 초안'));
      expect((await draftRepo.getDraft())?.titles[Language.ko], 'B 초안');

      // Account A logs back in -> sees only Account A's draft.
      userRepo.subject.add(_user('user-a'));
      await pumpEventQueue();
      expect((await draftRepo.getDraft())?.titles[Language.ko], 'A 비공개 초안');

      // Deleting A's draft leaves B's draft intact.
      await draftRepo.deleteDraft();
      expect(await draftRepo.getDraft(), isNull);
      userRepo.subject.add(_user('user-b'));
      await pumpEventQueue();
      expect((await draftRepo.getDraft())?.titles[Language.ko], 'B 초안');
    },
  );

  test('drafts are isolated across API channels for the same user', () async {
    userRepo.subject.add(_user('user-a'));
    await pumpEventQueue();

    channelRepo.setChannel(ApiChannel.production);
    await pumpEventQueue();
    await draftRepo.saveDraft(_draft('운영 초안'));
    expect((await draftRepo.getDraft())?.titles[Language.ko], '운영 초안');

    channelRepo.setChannel(ApiChannel.staging);
    await pumpEventQueue();
    expect(await draftRepo.getDraft(), isNull);

    await draftRepo.saveDraft(_draft('스테이징 초안'));
    expect((await draftRepo.getDraft())?.titles[Language.ko], '스테이징 초안');

    channelRepo.setChannel(ApiChannel.production);
    await pumpEventQueue();
    expect((await draftRepo.getDraft())?.titles[Language.ko], '운영 초안');
  });

  test(
    'legacy shared-key draft is preserved on disk without auto-restoring to any account',
    () async {
      // Close the initial repo/box and seed the legacy shared key directly.
      await HiveDraftSaveRepository.dispose(draftRepo);
      await Hive.close();

      final box = await Hive.openBox<NoticeWriteDraftModel>('_ziggle_4_draft');
      await box.put(
        '_ziggle_4_draft',
        NoticeWriteDraftModel.fromEntity(_draft('예전 공용 초안')),
      );
      await box.close();

      draftRepo = HiveDraftSaveRepository(userRepo, channelRepo);
      await draftRepo.init();

      // Neither account A nor account B auto-restores the legacy shared draft.
      for (final uuid in ['user-a', 'user-b']) {
        userRepo.subject.add(_user(uuid));
        await pumpEventQueue();
        expect(await draftRepo.getDraft(), isNull);
      }

      // The legacy shared-key entry remains intact on disk.
      final liveBox = Hive.box<NoticeWriteDraftModel>('_ziggle_4_draft');
      expect(liveBox.containsKey('_ziggle_4_draft'), isTrue);
      expect(
        liveBox.get('_ziggle_4_draft')?.toEntity().titles[Language.ko],
        '예전 공용 초안',
      );
    },
  );

  test('unconsented sentinel user cannot load or save drafts', () async {
    userRepo.subject.add(
      UserEntity(
        uuid: 'noconsent',
        name: 'noconsent',
        email: 'noconsent',
        studentId: null,
        consent: null,
      ),
    );
    await pumpEventQueue();
    expect(await draftRepo.getDraft(), isNull);
    await expectLater(draftRepo.saveDraft(_draft('미동의')), throwsStateError);
  });

  test('publishedNoticeId round-trips through Hive draft storage under per-notice key isolated from compose draft', () async {
    userRepo.subject.add(_user('user-a'));
    await pumpEventQueue();

    await draftRepo.saveDraft(_draft('새 공지 작성 중'));
    await draftRepo.saveDraft(
      const NoticeWriteDraftEntity(
        publishedNoticeId: 42,
        titles: {Language.en: 'Saved English 42'},
        bodies: {Language.en: '<p>Saved Body 42</p>'},
        aiTranslated: true,
      ),
      noticeId: 42,
    );
    await draftRepo.saveDraft(
      const NoticeWriteDraftEntity(
        publishedNoticeId: 99,
        titles: {Language.en: 'Saved English 99'},
        bodies: {Language.en: '<p>Saved Body 99</p>'},
      ),
      noticeId: 99,
    );

    expect(
      HiveDraftSaveRepository.scopedKey(
        channel: ApiChannel.production,
        userUuid: 'user-a',
        noticeId: 42,
      ),
      'draft:production:user-a:notice:42',
    );

    // Normal compose draft and per-notice drafts do not collide.
    expect((await draftRepo.getDraft())?.titles[Language.ko], '새 공지 작성 중');
    final restored42 = await draftRepo.getDraft(noticeId: 42);
    expect(restored42?.publishedNoticeId, 42);
    expect(restored42?.titles, {Language.en: 'Saved English 42'});
    expect(restored42?.bodies, {Language.en: '<p>Saved Body 42</p>'});
    expect(restored42?.aiTranslated, isTrue);

    // Overwriting and deleting the compose draft leaves linked notice drafts untouched.
    await draftRepo.saveDraft(_draft('다른 새 공지'));
    await draftRepo.deleteDraft();
    expect(await draftRepo.getDraft(), isNull);
    expect((await draftRepo.getDraft(noticeId: 42))?.titles[Language.en], 'Saved English 42');
    expect((await draftRepo.getDraft(noticeId: 99))?.titles[Language.en], 'Saved English 99');

    // Deleting one linked notice draft leaves other linked drafts untouched.
    await draftRepo.deleteDraft(noticeId: 42);
    expect(await draftRepo.getDraft(noticeId: 42), isNull);
    expect((await draftRepo.getDraft(noticeId: 99))?.titles[Language.en], 'Saved English 99');

    // Linked drafts are also scoped by account and API channel.
    userRepo.subject.add(_user('user-b'));
    await pumpEventQueue();
    expect(await draftRepo.getDraft(noticeId: 99), isNull);
    userRepo.subject.add(_user('user-a'));
    channelRepo.setChannel(ApiChannel.staging);
    await pumpEventQueue();
    expect(await draftRepo.getDraft(noticeId: 99), isNull);
    channelRepo.setChannel(ApiChannel.production);
    await pumpEventQueue();
    expect((await draftRepo.getDraft(noticeId: 99))?.titles[Language.en], 'Saved English 99');
  });
}
