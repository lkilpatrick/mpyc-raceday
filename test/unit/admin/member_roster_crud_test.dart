import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mpyc_raceday/features/admin/data/member_roster.dart';
import 'package:raceday_domain/data.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

class _InMemoryMembers implements MemberRepository {
  final store = <String, Member>{};
  var _seq = 0;

  @override
  Stream<List<Member>> watchMembers(String clubId, {bool activeOnly = false}) =>
      Stream.value(
        store.values
            .where((m) => m.clubId == clubId && (!activeOnly || m.isActive))
            .toList(),
      );

  @override
  Future<Member?> getMember(String memberId) async => store[memberId];

  @override
  Stream<Member?> watchMyMember(String clubId) => const Stream.empty();

  @override
  Future<void> updateMyProfile(
    String clubId,
    MemberProfileUpdate update,
  ) async {}

  @override
  Future<String> saveMember(Member member) async {
    final id = member.id.isEmpty ? 'member-${++_seq}' : member.id;
    store[id] = Member(
      id: id,
      clubId: member.clubId,
      userId: member.userId,
      firstName: member.firstName,
      lastName: member.lastName,
      email: member.email,
      mobileNumber: member.mobileNumber,
      memberNumber: member.memberNumber,
      membershipStatus: member.membershipStatus,
      membershipCategory: member.membershipCategory,
      memberTags: member.memberTags,
      clubspotId: member.clubspotId,
      signalNumber: member.signalNumber,
      boatName: member.boatName,
      sailNumber: member.sailNumber,
      boatClass: member.boatClass,
      phrfRating: member.phrfRating,
      emergencyContactName: member.emergencyContactName,
      emergencyContactPhone: member.emergencyContactPhone,
      profilePhotoUrl: member.profilePhotoUrl,
      boatPhotoUrl: member.boatPhotoUrl,
      appMode: member.appMode,
      notificationsEnabled: member.notificationsEnabled,
      isActive: member.isActive,
      lastSyncedAt: member.lastSyncedAt,
      lastLoginAt: member.lastLoginAt,
    );
    return id;
  }

  @override
  Future<void> deleteMember(String memberId) async {
    store.remove(memberId);
  }
}

void main() {
  group('MemberRosterActions RBAC & CRUD', () {
    late _InMemoryMembers members;
    late List<({Uri url, Map<String, dynamic> body})> rpcCalls;
    late MemberRosterActions actions;

    setUp(() {
      members = _InMemoryMembers();
      rpcCalls = [];
      final httpClient = MockClient((req) async {
        final body = req.body.isEmpty
            ? <String, dynamic>{}
            : jsonDecode(req.body) as Map<String, dynamic>;
        rpcCalls.add((url: req.url, body: body));
        return http.Response('', 204, request: req);
      });
      final db = SupabaseClient(
        'https://example.supabase.co',
        'test-anon-key',
        httpClient: httpClient,
      );
      actions = MemberRosterActions(clubId: 'mpyc', members: members, db: db);
    });

    test('create, update, deactivate, reactivate, and delete member', () async {
      final id = await actions.save({
        'firstName': 'Alex',
        'lastName': 'Sailor',
        'email': 'alex@example.com',
        'boatName': 'Kestrel',
        'sailNumber': '42',
        'phrfRating': 126,
        'isActive': true,
      });

      var stored = await members.getMember(id);
      expect(stored, isNotNull);
      expect(stored!.firstName, 'Alex');
      expect(stored.boatName, 'Kestrel');
      expect(stored.phrfRating, 126);
      expect(stored.isActive, isTrue);

      final asMap = memberToMap(stored, {AppRole.skipper});
      expect(asMap['roles'], ['skipper']);

      await actions.save({...asMap, 'boatName': 'Zephyr', 'phrfRating': 114});
      stored = await members.getMember(id);
      expect(stored!.boatName, 'Zephyr');
      expect(stored.phrfRating, 114);

      await actions.setActive(memberToMap(stored, {AppRole.skipper}), false);
      stored = await members.getMember(id);
      expect(stored!.isActive, isFalse);

      await actions.setActive(memberToMap(stored, {AppRole.skipper}), true);
      stored = await members.getMember(id);
      expect(stored!.isActive, isTrue);

      await actions.delete(id);
      expect(await members.getMember(id), isNull);
    });

    test(
      'setRole routes role additions and removals through assign_club_roles RPC',
      () async {
        final member = {
          'id': 'm1',
          'userId': 'u-linked',
          'firstName': 'Pat',
          'lastName': 'Skipper',
          'roles': ['skipper'],
        };

        await actions.setRole(member, 'rc_chair', add: true);
        expect(rpcCalls, hasLength(1));
        expect(rpcCalls.last.url.path, '/rest/v1/rpc/assign_club_roles');
        expect(rpcCalls.last.body['p_club'], 'mpyc');
        expect(rpcCalls.last.body['p_user'], 'u-linked');
        expect(
          rpcCalls.last.body['p_roles'],
          unorderedEquals(['skipper', 'rc_chair']),
        );

        await actions.setRole(
          {
            ...member,
            'roles': ['skipper', 'rc_chair'],
          },
          'skipper',
          add: false,
        );
        expect(rpcCalls, hasLength(2));
        expect(rpcCalls.last.body['p_roles'], ['rc_chair']);
      },
    );

    test('setRole rejects unlinked roster rows with StateError', () async {
      final unlinked = {
        'id': 'm2',
        'userId': null,
        'firstName': 'Unlinked',
        'lastName': 'Member',
        'roles': <String>[],
      };

      await expectLater(
        actions.setRole(unlinked, 'rc_chair', add: true),
        throwsA(isA<StateError>()),
      );
      expect(rpcCalls, isEmpty);
    });
  });
}
