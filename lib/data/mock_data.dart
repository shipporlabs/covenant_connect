import '../models/member.dart';
import '../models/chat_message.dart';
import '../models/community_event.dart';
import '../models/sound_item.dart';
import '../models/membership_plan.dart';

/// Static in-memory data standing in for the real Supabase-backed API.
/// Replace calls to these lists with real repository/API calls when wiring
/// this UI up to the existing Covenant Connect backend.
class MockData {
  MockData._();

  static const List<Member> members = [
    Member(
      id: '1',
      name: 'Adedipe',
      age: 31,
      city: 'Lagos, Nigeria',
      maritalStatus: 'Never married',
      tags: ['ID verified', 'Within a year', 'Redeemed Church'],
      faithJourney: 'Raised in church, surrendered fully at 24.',
      prayingFor: 'A partner who leads with gentleness.',
      avatarSeed: 0,
    ),
    Member(id: '2', name: 'Ruth', age: 28, city: 'Abuja', maritalStatus: 'Never married', avatarSeed: 1),
    Member(id: '3', name: 'Esther', age: 30, city: 'Lagos', maritalStatus: 'Never married', avatarSeed: 2),
    Member(id: '4', name: 'Sarah', age: 27, city: 'Ibadan', maritalStatus: 'Never married', avatarSeed: 0),
    Member(id: '5', name: 'Naomi', age: 33, city: 'Port Harcourt', maritalStatus: 'Never married', avatarSeed: 1),
    Member(id: '6', name: 'Deborah', age: 29, city: 'Lagos', maritalStatus: 'Never married', avatarSeed: 2),
    Member(id: '7', name: 'Hannah', age: 26, city: 'Jos', maritalStatus: 'Never married', avatarSeed: 0),
  ];

  static const List<Conversation> conversations = [
    Conversation(
      id: '1',
      name: 'Adedipe',
      online: true,
      lastMessage: 'Yes, Saturday evening works well.',
      time: '8:15',
      avatarSeed: 0,
    ),
    Conversation(
      id: '2',
      name: 'Esther',
      online: false,
      lastMessage: 'Good morning! Praying for your week.',
      time: 'Yesterday',
      avatarSeed: 2,
    ),
  ];

  static const List<ChatMessage> conversationMessages = [
    ChatMessage(
      text: "Good morning Grace. I read your answer about serving in the children's ministry — that stayed with me.",
      isMe: false,
      time: '8:12',
    ),
    ChatMessage(
      text: 'Good morning! That ministry has taught me more patience than anything else has.',
      isMe: true,
      time: '8:15',
      read: true,
    ),
    ChatMessage(
      text: 'Would you be open to a call this weekend, after prayer meeting?',
      isMe: false,
      time: '8:12',
    ),
    ChatMessage(
      text: 'Yes, Saturday evening works well.',
      isMe: true,
      time: '8:15',
      read: true,
    ),
  ];

  static const List<CommunityEvent> events = [
    CommunityEvent(
      id: '1',
      title: 'Covenant Conversations',
      dateLabel: 'Sat 20 Sep · 5:00 PM WAT',
      location: 'Ikeja, Lagos',
      rsvped: true,
      avatarSeed: 0,
    ),
    CommunityEvent(
      id: '2',
      title: 'Praying Towards Marriage',
      dateLabel: 'Wed 24 Sep · 7:30 PM WAT',
      location: 'Online · Zoom',
      spacesLeft: 12,
      avatarSeed: 1,
    ),
    CommunityEvent(
      id: '3',
      title: 'Singles & Scripture Brunch',
      dateLabel: 'Sat 4 Oct · 11:00 AM WAT',
      location: 'Wuse II, Abuja',
      spacesLeft: 12,
      avatarSeed: 2,
    ),
  ];

  static const List<SoundItem> soundItems = [
    SoundItem(id: '1', title: 'Set Apart', category: 'Worship', duration: '6 min', avatarSeed: 0),
    SoundItem(id: '2', title: 'Praying With Purpose', category: 'Teaching', duration: '22 min', avatarSeed: 1),
    SoundItem(id: '3', title: 'He Kept Me', category: 'Testimony', duration: '11 min', avatarSeed: 2),
    SoundItem(id: '4', title: 'Stillness Challenge', category: 'Pack', duration: '5 days', avatarSeed: 0),
    SoundItem(id: '5', title: 'Songs for the Wait', category: 'Worship', duration: '31 min', avatarSeed: 1),
  ];

  static const List<MembershipPlan> plans = [
    MembershipPlan(name: 'Seeker', price: 'Free', features: '3 matches · 3 connects daily'),
    MembershipPlan(name: 'Silver', price: 'NGN 3,600/mo', features: '10 matches · 10 connects daily', isCurrent: true),
    MembershipPlan(
      name: 'Gold',
      price: 'NGN 9,000/mo',
      features: '15 matches · 15 connects · priority intros',
      mostChosen: true,
    ),
    MembershipPlan(name: 'Platinum', price: 'NGN 23,400/mo', features: 'Unlimited matches & connects · matchmaker'),
  ];

  static const List<String> questionnaireOptions = [
    'Marriage within a year',
    'Marriage in 1-2 years',
    'Marriage in 2-3 years',
    'When the time is right',
  ];
}
