import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/entry/entry_screen.dart';
import '../features/rooms/room_screen.dart';
import '../features/rooms/room_settings_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/social/friends_screen.dart';
import '../features/social/profile_screen.dart';

/// The app's Navigator. The player layer sits above it, so it opens sheets through this key.
final rootNavigatorKey = GlobalKey<NavigatorState>();

/// Routes (architecture.md section 5.2). `/` decides between welcome and rooms.
final goRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/',
    routes: [
      GoRoute(
        path: '/',
        name: 'home',
        builder: (context, state) => const EntryScreen(),
      ),
      GoRoute(
        path: '/rooms/:roomId',
        name: 'room',
        builder: (context, state) =>
            RoomScreen(roomId: state.pathParameters['roomId']!),
      ),
      GoRoute(
        path: '/rooms/:roomId/settings',
        name: 'roomSettings',
        builder: (context, state) =>
            RoomSettingsScreen(roomId: state.pathParameters['roomId']!),
      ),
      GoRoute(
        path: '/friends',
        name: 'friends',
        builder: (context, state) => const FriendsScreen(),
      ),
      GoRoute(
        path: '/profile',
        name: 'myProfile',
        builder: (context, state) => const ProfileScreen(),
      ),
      GoRoute(
        path: '/profile/:userId',
        name: 'profile',
        builder: (context, state) =>
            ProfileScreen(userId: state.pathParameters['userId']),
      ),
      GoRoute(
        path: '/settings',
        name: 'settings',
        builder: (context, state) => const SettingsScreen(),
      ),
    ],
  );
});
