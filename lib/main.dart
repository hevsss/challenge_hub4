import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:async';
import 'dart:math';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:shimmer/shimmer.dart';
import 'dart:io';

// Initialize Firebase
Future<void> initializeFirebase() async {
  await Firebase.initializeApp(
    options: FirebaseOptions(
      apiKey: "YOUR_API_KEY",
      appId: "YOUR_APP_ID",
      messagingSenderId: "YOUR_MESSAGING_SENDER_ID",
      projectId: "YOUR_PROJECT_ID",
      authDomain: "YOUR_AUTH_DOMAIN",
      storageBucket: "YOUR_STORAGE_BUCKET",
    ),
  );
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  await initializeFirebase();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => ChallengeProvider()),
        ChangeNotifierProvider(create: (_) => GroupProvider()),
        ChangeNotifierProvider(create: (_) => MotionSensorProvider()),
      ],
      child: const ChallengeHubApp(),
    ),
  );
}

// ==================== MODELS ====================
enum ChallengeType { fitness, study, custom }

// Define PARTICIPANT class FIRST
class Participant {
  final String userId;
  final String name;
  final String avatarUrl;
  final double progress;
  final int score;
  final DateTime joinedAt;
  final bool hasPaidStake;

  Participant({
    required this.userId,
    required this.name,
    this.avatarUrl = '',
    this.progress = 0.0,
    this.score = 0,
    required this.joinedAt,
    this.hasPaidStake = false,
  });

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'name': name,
      'avatarUrl': avatarUrl,
      'progress': progress,
      'score': score,
      'joinedAt': joinedAt.millisecondsSinceEpoch,
      'hasPaidStake': hasPaidStake,
    };
  }

  factory Participant.fromMap(Map<String, dynamic> map) {
    return Participant(
      userId: map['userId'],
      name: map['name'],
      avatarUrl: map['avatarUrl'] ?? '',
      progress: map['progress']?.toDouble() ?? 0.0,
      score: map['score'] ?? 0,
      joinedAt: DateTime.fromMillisecondsSinceEpoch(map['joinedAt']),
      hasPaidStake: map['hasPaidStake'] ?? false,
    );
  }
}

// Define LEADERBOARD ENTRY class SECOND
class LeaderboardEntry {
  final String userId;
  final String name;
  final String avatarUrl;
  final int score;
  final int rank;
  final double progress;

  LeaderboardEntry({
    required this.userId,
    required this.name,
    this.avatarUrl = '',
    required this.score,
    required this.rank,
    required this.progress,
  });

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'name': name,
      'avatarUrl': avatarUrl,
      'score': score,
      'rank': rank,
      'progress': progress,
    };
  }

  factory LeaderboardEntry.fromMap(Map<String, dynamic> map) {
    return LeaderboardEntry(
      userId: map['userId'],
      name: map['name'],
      avatarUrl: map['avatarUrl'] ?? '',
      score: map['score'],
      rank: map['rank'],
      progress: map['progress']?.toDouble() ?? 0.0,
    );
  }
}

// Define CHALLENGE class THIRD
class Challenge {
  final String id;
  final String groupId;
  final String title;
  final ChallengeType type;
  final String description;
  final Map<String, dynamic> goal;
  final List<Participant> participants;
  final DateTime startDate;
  final DateTime endDate;
  final Map<String, dynamic>? rewards;
  final bool hasStake;
  final double stakeAmount;
  final bool isActive;
  final List<LeaderboardEntry> leaderboard;
  final String? customUnit;
  final int maxParticipants;
  final DateTime createdAt;
  final String groupName;
  final double progress;
  final String createdBy;

  Challenge({
    required this.id,
    required this.groupId,
    required this.title,
    required this.type,
    required this.description,
    required this.goal,
    required List<Participant> participants,
    required this.startDate,
    required this.endDate,
    this.rewards,
    this.hasStake = false,
    this.stakeAmount = 0.0,
    this.isActive = true,
    List<LeaderboardEntry> leaderboard = const [],
    this.customUnit,
    this.maxParticipants = 10,
    required this.createdAt,
    this.groupName = '',
    this.progress = 0.0,
    required this.createdBy,
  }) : participants = participants,
        leaderboard = leaderboard;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'groupId': groupId,
      'title': title,
      'type': type.toString().split('.').last,
      'description': description,
      'goal': goal,
      'participants': participants.map((p) => p.toMap()).toList(),
      'startDate': startDate.millisecondsSinceEpoch,
      'endDate': endDate.millisecondsSinceEpoch,
      'rewards': rewards,
      'hasStake': hasStake,
      'stakeAmount': stakeAmount,
      'isActive': isActive,
      'leaderboard': leaderboard.map((l) => l.toMap()).toList(),
      'customUnit': customUnit,
      'maxParticipants': maxParticipants,
      'createdAt': createdAt.millisecondsSinceEpoch,
      'groupName': groupName,
      'progress': progress,
      'createdBy': createdBy,
    };
  }

  factory Challenge.fromMap(Map<String, dynamic> map) {
    return Challenge(
      id: map['id'],
      groupId: map['groupId'],
      title: map['title'],
      type: ChallengeType.values.firstWhere(
            (e) => e.toString().split('.').last == map['type'],
        orElse: () => ChallengeType.fitness,
      ),
      description: map['description'],
      goal: Map<String, dynamic>.from(map['goal']),
      participants: List<Participant>.from(
        (map['participants'] as List).map((p) => Participant.fromMap(p)),
      ),
      startDate: DateTime.fromMillisecondsSinceEpoch(map['startDate']),
      endDate: DateTime.fromMillisecondsSinceEpoch(map['endDate']),
      rewards: map['rewards'] != null ? Map<String, dynamic>.from(map['rewards']) : null,
      hasStake: map['hasStake'] ?? false,
      stakeAmount: map['stakeAmount']?.toDouble() ?? 0.0,
      isActive: map['isActive'] ?? true,
      leaderboard: List<LeaderboardEntry>.from(
        (map['leaderboard'] as List? ?? []).map((l) => LeaderboardEntry.fromMap(l)),
      ),
      customUnit: map['customUnit'],
      maxParticipants: map['maxParticipants'] ?? 10,
      createdAt: DateTime.fromMillisecondsSinceEpoch(map['createdAt']),
      groupName: map['groupName'] ?? '',
      progress: map['progress']?.toDouble() ?? 0.0,
      createdBy: map['createdBy'],
    );
  }

  double get progressPercentage => progress / goal['value'];
  bool get isCompleted => DateTime.now().isAfter(endDate);
  bool get isUpcoming => DateTime.now().isBefore(startDate);
  bool get isOngoing => DateTime.now().isAfter(startDate) && DateTime.now().isBefore(endDate);
  int get daysRemaining => endDate.difference(DateTime.now()).inDays;
  int get totalDuration => endDate.difference(startDate).inDays;

  String get goalUnit {
    switch (type) {
      case ChallengeType.fitness:
        return 'calories';
      case ChallengeType.study:
        return 'questions';
      case ChallengeType.custom:
        return customUnit ?? 'units';
    }
  }
}

// Define USER class FOURTH
class AppUser {
  final String id;
  final String name;
  final String email;
  final String avatarUrl;
  final int level;
  final int experience;
  final int points;
  final List<String> badges;
  final Map<String, dynamic> stats;
  final int currentStreak;
  final int highestStreak;
  final DateTime joinDate;
  final String theme;
  final List<String> unlockedFeatures;
  final List<String> subscribedGroups;
  final int totalCalories;
  final String provider;
  final DateTime lastActive;
  final List<String> friends;
  final String bio;

  AppUser({
    required this.id,
    required this.name,
    required this.email,
    this.avatarUrl = '',
    this.level = 1,
    this.experience = 0,
    this.points = 0,
    this.badges = const [],
    this.stats = const {},
    this.currentStreak = 0,
    this.highestStreak = 0,
    required this.joinDate,
    this.theme = 'default',
    this.unlockedFeatures = const [],
    this.subscribedGroups = const [],
    this.totalCalories = 0,
    this.provider = 'google',
    required this.lastActive,
    this.friends = const [],
    this.bio = '',
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'email': email,
      'avatarUrl': avatarUrl,
      'level': level,
      'experience': experience,
      'points': points,
      'badges': badges,
      'stats': stats,
      'currentStreak': currentStreak,
      'highestStreak': highestStreak,
      'joinDate': joinDate.millisecondsSinceEpoch,
      'theme': theme,
      'unlockedFeatures': unlockedFeatures,
      'subscribedGroups': subscribedGroups,
      'totalCalories': totalCalories,
      'provider': provider,
      'lastActive': lastActive.millisecondsSinceEpoch,
      'friends': friends,
      'bio': bio,
    };
  }

  factory AppUser.fromMap(Map<String, dynamic> map) {
    return AppUser(
      id: map['id'],
      name: map['name'],
      email: map['email'],
      avatarUrl: map['avatarUrl'] ?? '',
      level: map['level'] ?? 1,
      experience: map['experience'] ?? 0,
      points: map['points'] ?? 0,
      badges: List<String>.from(map['badges'] ?? []),
      stats: Map<String, dynamic>.from(map['stats'] ?? {}),
      currentStreak: map['currentStreak'] ?? 0,
      highestStreak: map['highestStreak'] ?? 0,
      joinDate: DateTime.fromMillisecondsSinceEpoch(map['joinDate']),
      theme: map['theme'] ?? 'default',
      unlockedFeatures: List<String>.from(map['unlockedFeatures'] ?? []),
      subscribedGroups: List<String>.from(map['subscribedGroups'] ?? []),
      totalCalories: map['totalCalories'] ?? 0,
      provider: map['provider'] ?? 'google',
      lastActive: DateTime.fromMillisecondsSinceEpoch(map['lastActive']),
      friends: List<String>.from(map['friends'] ?? []),
      bio: map['bio'] ?? '',
    );
  }

  int get experienceToNextLevel => level * 1000;
  double get levelProgress => experience / experienceToNextLevel;
}

// Define GROUP class FIFTH
class Group {
  final String id;
  final String name;
  final String description;
  final String adminId;
  final List<String> members;
  final ChallengeType challengeType;
  final bool isPrivate;
  final DateTime createdAt;
  final String joinCode;
  final String? coverImage;
  final List<String> activeChallenges;
  final bool isSubscribed;
  final int memberCount;
  final String adminName;
  final String adminAvatar;

  Group({
    required this.id,
    required this.name,
    required this.description,
    required this.adminId,
    required this.members,
    required this.challengeType,
    this.isPrivate = true,
    required this.createdAt,
    this.joinCode = '',
    this.coverImage,
    this.activeChallenges = const [],
    this.isSubscribed = false,
    this.memberCount = 0,
    this.adminName = '',
    this.adminAvatar = '',
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'description': description,
      'adminId': adminId,
      'members': members,
      'challengeType': challengeType.toString().split('.').last,
      'isPrivate': isPrivate,
      'createdAt': createdAt.millisecondsSinceEpoch,
      'joinCode': joinCode,
      'coverImage': coverImage,
      'activeChallenges': activeChallenges,
      'adminName': adminName,
      'adminAvatar': adminAvatar,
    };
  }

  factory Group.fromMap(Map<String, dynamic> map) {
    return Group(
      id: map['id'],
      name: map['name'],
      description: map['description'],
      adminId: map['adminId'],
      members: List<String>.from(map['members'] ?? []),
      challengeType: ChallengeType.values.firstWhere(
            (e) => e.toString().split('.').last == map['challengeType'],
        orElse: () => ChallengeType.fitness,
      ),
      isPrivate: map['isPrivate'] ?? true,
      createdAt: DateTime.fromMillisecondsSinceEpoch(map['createdAt']),
      joinCode: map['joinCode'] ?? '',
      coverImage: map['coverImage'],
      activeChallenges: List<String>.from(map['activeChallenges'] ?? []),
      adminName: map['adminName'] ?? '',
      adminAvatar: map['adminAvatar'] ?? '',
    );
  }
}

// ==================== BLACK NEON THEME ====================
final blackNeonTheme = ThemeData(
  brightness: Brightness.dark,
  primaryColor: Colors.black,
  scaffoldBackgroundColor: Colors.black,
  colorScheme: ColorScheme.dark(
    primary: Colors.purpleAccent,
    secondary: Colors.cyanAccent,
    surface: Color(0xFF111111),
    background: Colors.black,
    onBackground: Colors.white,
  ),
  appBarTheme: AppBarTheme(
    color: Colors.black,
    elevation: 0,
    iconTheme: IconThemeData(color: Colors.purpleAccent),
    titleTextStyle: TextStyle(
      color: Colors.purpleAccent,
      fontSize: 20,
      fontWeight: FontWeight.bold,
      fontFamily: 'Monospace',
    ),
  ),
  cardTheme: CardThemeData(
    elevation: 4,
    color: Color(0xFF1A1A1A),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
    ),
    shadowColor: Colors.purpleAccent.withOpacity(0.3),
  ),
  textTheme: TextTheme(
    displayLarge: TextStyle(
      color: Colors.purpleAccent,
      fontSize: 32,
      fontWeight: FontWeight.bold,
      shadows: [
        Shadow(
          color: Colors.purpleAccent,
          blurRadius: 10,
        ),
      ],
    ),
    displayMedium: TextStyle(
      color: Colors.cyanAccent,
      fontSize: 24,
      fontWeight: FontWeight.bold,
      shadows: [
        Shadow(
          color: Colors.cyanAccent,
          blurRadius: 8,
        ),
      ],
    ),
    titleLarge: TextStyle(
      color: Colors.purpleAccent,
      fontSize: 20,
      fontWeight: FontWeight.bold,
    ),
    bodyLarge: TextStyle(color: Colors.white),
    bodyMedium: TextStyle(color: Colors.grey[300]),
  ),
  buttonTheme: ButtonThemeData(
    buttonColor: Colors.purpleAccent,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    ),
  ),
  elevatedButtonTheme: ElevatedButtonThemeData(
    style: ElevatedButton.styleFrom(
      backgroundColor: Colors.purpleAccent,
      foregroundColor: Colors.black,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      padding: EdgeInsets.symmetric(vertical: 16, horizontal: 32),
      textStyle: TextStyle(
        fontWeight: FontWeight.bold,
        fontSize: 16,
      ),
    ),
  ),
  inputDecorationTheme: InputDecorationTheme(
    filled: true,
    fillColor: Color(0xFF1A1A1A),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: Colors.purpleAccent),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: Colors.cyanAccent),
    ),
    labelStyle: TextStyle(color: Colors.grey[400]),
    hintStyle: TextStyle(color: Colors.grey[500]),
  ),
);

// ==================== FIREBASE SERVICES ====================
class FirebaseService {
  static final FirebaseAuth _auth = FirebaseAuth.instance;
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static final FirebaseStorage _storage = FirebaseStorage.instance;
  static final GoogleSignIn _googleSignIn = GoogleSignIn();

  // User Collection
  static CollectionReference get usersCollection => _firestore.collection('users');

  // Groups Collection
  static CollectionReference get groupsCollection => _firestore.collection('groups');

  // Challenges Collection
  static CollectionReference get challengesCollection => _firestore.collection('challenges');

  // Friends Collection
  static CollectionReference get friendsCollection => _firestore.collection('friends');

  // Google Sign In
  static Future<UserCredential?> signInWithGoogle() async {
    try {
      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();
      if (googleUser == null) return null;

      final GoogleSignInAuthentication googleAuth = await googleUser.authentication;
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      final UserCredential userCredential = await _auth.signInWithCredential(credential);

      // Create or update user profile
      await _createOrUpdateUserProfile(userCredential.user!);

      return userCredential;
    } catch (e) {
      print('Google Sign In Error: $e');
      return null;
    }
  }

  // Create or Update User Profile
  static Future<void> _createOrUpdateUserProfile(User user) async {
    final userRef = usersCollection.doc(user.uid);
    final userDoc = await userRef.get();

    if (!userDoc.exists) {
      // New user
      final newUser = AppUser(
        id: user.uid,
        name: user.displayName ?? 'Challenger',
        email: user.email ?? '',
        avatarUrl: user.photoURL ?? '',
        joinDate: DateTime.now(),
        lastActive: DateTime.now(),
        bio: 'New challenger ready to compete!',
        stats: {
          'totalChallenges': 0,
          'completedChallenges': 0,
          'totalPoints': 0,
          'avgProgress': 0,
          'totalCalories': 0,
          'totalSteps': 0,
        },
      );

      await userRef.set(newUser.toMap());
    } else {
      // Update last active
      await userRef.update({'lastActive': DateTime.now().millisecondsSinceEpoch});
    }
  }

  // Get Current User
  static User? get currentUser => _auth.currentUser;

  // Sign Out
  static Future<void> signOut() async {
    await _auth.signOut();
    await _googleSignIn.signOut();
  }

  // Stream User Profile
  static Stream<AppUser?> streamUser(String userId) {
    return usersCollection.doc(userId).snapshots().map((snapshot) {
      if (snapshot.exists) {
        return AppUser.fromMap(snapshot.data() as Map<String, dynamic>);
      }
      return null;
    });
  }

  // Update User Profile
  static Future<void> updateUserProfile(String userId, Map<String, dynamic> updates) async {
    await usersCollection.doc(userId).update(updates);
  }

  // Create Group
  static Future<String> createGroup(Group group) async {
    final docRef = groupsCollection.doc();
    await docRef.set(group.toMap());
    return docRef.id;
  }

  // Join Group
  static Future<void> joinGroup(String groupId, String userId) async {
    final groupRef = groupsCollection.doc(groupId);
    await FirebaseFirestore.instance.runTransaction((transaction) async {
      final groupDoc = await transaction.get(groupRef);
      if (groupDoc.exists) {
        final members = List<String>.from(groupDoc['members'] ?? []);
        if (!members.contains(userId)) {
          members.add(userId);
          transaction.update(groupRef, {'members': members});

          // Add group to user's subscribed groups
          final userRef = usersCollection.doc(userId);
          final userDoc = await transaction.get(userRef);
          if (userDoc.exists) {
            final subscribedGroups = List<String>.from(userDoc['subscribedGroups'] ?? []);
            subscribedGroups.add(groupId);
            transaction.update(userRef, {'subscribedGroups': subscribedGroups});
          }
        }
      }
    });
  }

  // Create Challenge
  static Future<String> createChallenge(Challenge challenge) async {
    final docRef = challengesCollection.doc();
    final challengeWithId = Challenge(
      id: docRef.id,
      groupId: challenge.groupId,
      title: challenge.title,
      type: challenge.type,
      description: challenge.description,
      goal: challenge.goal,
      participants: challenge.participants,
      startDate: challenge.startDate,
      endDate: challenge.endDate,
      rewards: challenge.rewards,
      hasStake: challenge.hasStake,
      stakeAmount: challenge.stakeAmount,
      isActive: challenge.isActive,
      leaderboard: challenge.leaderboard,
      customUnit: challenge.customUnit,
      maxParticipants: challenge.maxParticipants,
      createdAt: challenge.createdAt,
      groupName: challenge.groupName,
      progress: challenge.progress,
      createdBy: challenge.createdBy,
    );

    await docRef.set(challengeWithId.toMap());

    // Add challenge to group
    final groupRef = groupsCollection.doc(challenge.groupId);
    await groupRef.update({
      'activeChallenges': FieldValue.arrayUnion([docRef.id])
    });

    return docRef.id;
  }

  // Update Challenge Progress
  static Future<void> updateChallengeProgress(String challengeId, String userId, double progress) async {
    final challengeRef = challengesCollection.doc(challengeId);

    await FirebaseFirestore.instance.runTransaction((transaction) async {
      final challengeDoc = await transaction.get(challengeRef);
      if (challengeDoc.exists) {
        final participants = List<Map<String, dynamic>>.from(challengeDoc['participants'] ?? []);

        final participantIndex = participants.indexWhere((p) => p['userId'] == userId);
        if (participantIndex != -1) {
          participants[participantIndex]['progress'] = progress;
          participants[participantIndex]['score'] = progress.toInt();
        } else {
          participants.add({
            'userId': userId,
            'name': 'User',
            'avatarUrl': '',
            'progress': progress,
            'score': progress.toInt(),
            'joinedAt': DateTime.now().millisecondsSinceEpoch,
            'hasPaidStake': false,
          });
        }

        transaction.update(challengeRef, {'participants': participants});
      }
    });
  }

  // Stream Groups
  static Stream<List<Group>> streamGroups() {
    return groupsCollection.snapshots().map((snapshot) {
      return snapshot.docs.map((doc) {
        final data = doc.data() as Map<String, dynamic>;
        return Group.fromMap({...data, 'id': doc.id});
      }).toList();
    });
  }

  // Stream Challenges
  static Stream<List<Challenge>> streamChallenges() {
    return challengesCollection.snapshots().map((snapshot) {
      return snapshot.docs.map((doc) {
        final data = doc.data() as Map<String, dynamic>;
        return Challenge.fromMap({...data, 'id': doc.id});
      }).toList();
    });
  }

  // Upload Profile Image
  static Future<String> uploadProfileImage(String userId, File image) async {
    try {
      final ref = _storage.ref().child('profile_images/$userId/${DateTime.now().millisecondsSinceEpoch}.jpg');
      await ref.putFile(image);
      return await ref.getDownloadURL();
    } catch (e) {
      print('Error uploading image: $e');
      rethrow;
    }
  }

  // Search Users
  static Future<List<AppUser>> searchUsers(String query) async {
    final snapshot = await usersCollection
        .where('name', isGreaterThanOrEqualTo: query)
        .where('name', isLessThanOrEqualTo: query + '\uf8ff')
        .limit(10)
        .get();

    return snapshot.docs.map((doc) {
      return AppUser.fromMap({...doc.data() as Map<String, dynamic>, 'id': doc.id});
    }).toList();
  }

  // Add Friend
  static Future<void> addFriend(String userId, String friendId) async {
    final batch = _firestore.batch();

    final userRef = usersCollection.doc(userId);
    final friendRef = usersCollection.doc(friendId);

    batch.update(userRef, {'friends': FieldValue.arrayUnion([friendId])});
    batch.update(friendRef, {'friends': FieldValue.arrayUnion([userId])});

    await batch.commit();
  }
}

// ==================== PROVIDERS WITH FIREBASE ====================
class AuthProvider extends ChangeNotifier {
  AppUser? _currentUser;
  bool _isLoading = false;
  String? _error;

  AppUser? get currentUser => _currentUser;
  bool get isLoading => _isLoading;
  bool get isAuthenticated => _currentUser != null;
  String? get error => _error;

  StreamSubscription? _userSubscription;

  AuthProvider() {
    _initAuthState();
  }

  void _initAuthState() {
    FirebaseAuth.instance.authStateChanges().listen((User? firebaseUser) {
      if (firebaseUser != null) {
        _loadUserProfile(firebaseUser.uid);
      } else {
        _currentUser = null;
        notifyListeners();
      }
    });
  }

  Future<void> _loadUserProfile(String userId) async {
    try {
      _userSubscription?.cancel();
      _userSubscription = FirebaseService.streamUser(userId).listen((user) {
        _currentUser = user;
        notifyListeners();
      });
    } catch (e) {
      _error = e.toString();
      notifyListeners();
    }
  }

  Future<bool> signInWithGoogle() async {
    try {
      _isLoading = true;
      _error = null;
      notifyListeners();

      final userCredential = await FirebaseService.signInWithGoogle();

      _isLoading = false;
      notifyListeners();

      return userCredential != null;
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> signOut() async {
    try {
      await FirebaseService.signOut();
      _currentUser = null;
      _userSubscription?.cancel();
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<void> updateProfile({
    String? name,
    String? bio,
    File? image,
  }) async {
    try {
      _isLoading = true;
      notifyListeners();

      final updates = <String, dynamic>{};

      if (name != null && name.isNotEmpty) {
        updates['name'] = name;
      }

      if (bio != null) {
        updates['bio'] = bio;
      }

      if (image != null) {
        final imageUrl = await FirebaseService.uploadProfileImage(_currentUser!.id, image);
        updates['avatarUrl'] = imageUrl;
      }

      if (updates.isNotEmpty) {
        await FirebaseService.updateUserProfile(_currentUser!.id, updates);
      }

      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _userSubscription?.cancel();
    super.dispose();
  }
}

class ChallengeProvider extends ChangeNotifier {
  List<Challenge> _challenges = [];
  List<Challenge> _activeChallenges = [];
  Challenge? _selectedChallenge;
  StreamSubscription? _challengesSubscription;

  List<Challenge> get challenges => _challenges;
  List<Challenge> get activeChallenges => _activeChallenges;
  Challenge? get selectedChallenge => _selectedChallenge;

  ChallengeProvider() {
    _loadChallenges();
  }

  void _loadChallenges() {
    _challengesSubscription?.cancel();
    _challengesSubscription = FirebaseService.streamChallenges().listen((challenges) {
      _challenges = challenges;
      _activeChallenges = challenges
          .where((c) => c.isActive && c.endDate.isAfter(DateTime.now()))
          .toList();
      notifyListeners();
    });
  }

  Future<String> createChallenge(Challenge challenge) async {
    return await FirebaseService.createChallenge(challenge);
  }

  Future<void> updateProgress(String challengeId, double progress) async {
    final userId = FirebaseService.currentUser?.uid;
    if (userId != null) {
      await FirebaseService.updateChallengeProgress(challengeId, userId, progress);
    }
  }

  @override
  void dispose() {
    _challengesSubscription?.cancel();
    super.dispose();
  }
}

class GroupProvider extends ChangeNotifier {
  List<Group> _groups = [];
  List<Group> _subscribedGroups = [];
  Group? _selectedGroup;
  StreamSubscription? _groupsSubscription;
  final AuthProvider _authProvider;

  GroupProvider() : _authProvider = AuthProvider() {
    _loadGroups();
  }

  List<Group> get groups => _groups;
  List<Group> get subscribedGroups => _subscribedGroups;
  Group? get selectedGroup => _selectedGroup;

  void _loadGroups() {
    _groupsSubscription?.cancel();
    _groupsSubscription = FirebaseService.streamGroups().listen((groups) {
      _groups = groups;

      // Filter subscribed groups based on current user
      if (_authProvider.currentUser != null) {
        _subscribedGroups = groups
            .where((group) => group.members.contains(_authProvider.currentUser!.id))
            .toList();
      } else {
        _subscribedGroups = [];
      }

      notifyListeners();
    });
  }

  Future<String> createGroup(Group group) async {
    return await FirebaseService.createGroup(group);
  }

  Future<void> joinGroup(String groupId) async {
    final userId = FirebaseService.currentUser?.uid;
    if (userId != null) {
      await FirebaseService.joinGroup(groupId, userId);
    }
  }

  @override
  void dispose() {
    _groupsSubscription?.cancel();
    super.dispose();
  }
}

class MotionSensorProvider extends ChangeNotifier {
  double _caloriesBurned = 0.0;
  double _stepCount = 0.0;
  bool _isMonitoring = false;
  StreamSubscription<AccelerometerEvent>? _accelerometerSubscription;
  Timer? _saveTimer;

  double get caloriesBurned => _caloriesBurned;
  double get stepCount => _stepCount;
  bool get isMonitoring => _isMonitoring;

  void startMonitoring() {
    _isMonitoring = true;
    _accelerometerSubscription = accelerometerEvents.listen((event) {
      final intensity = (event.x.abs() + event.y.abs() + event.z.abs()) / 3;
      final caloriesPerMotion = intensity * 0.001;
      _caloriesBurned += caloriesPerMotion;

      if (intensity > 0.5) {
        _stepCount += 0.5;
      }

      notifyListeners();
    });

    // Save to Firebase every 30 seconds
    _saveTimer = Timer.periodic(Duration(seconds: 30), (timer) {
      _saveToFirebase();
    });
  }

  void stopMonitoring() {
    _isMonitoring = false;
    _accelerometerSubscription?.cancel();
    _accelerometerSubscription = null;
    _saveTimer?.cancel();
    _saveTimer = null;

    // Save final values
    _saveToFirebase();
  }

  void _saveToFirebase() {
    final userId = FirebaseService.currentUser?.uid;
    if (userId != null && _caloriesBurned > 0) {
      FirebaseService.usersCollection.doc(userId).update({
        'stats.totalCalories': FieldValue.increment(_caloriesBurned.toInt()),
        'stats.totalSteps': FieldValue.increment(_stepCount.toInt()),
      });
    }
  }

  void reset() {
    _caloriesBurned = 0.0;
    _stepCount = 0.0;
    notifyListeners();
  }

  @override
  void dispose() {
    _accelerometerSubscription?.cancel();
    _saveTimer?.cancel();
    super.dispose();
  }
}

// ==================== GAME-LIKE SPLASH SCREEN ====================
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _progressAnimation;
  late Animation<double> _scaleAnimation;
  late Animation<double> _glowAnimation;
  double _progressValue = 0.0;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      duration: const Duration(seconds: 5),
      vsync: this,
    );

    _progressAnimation = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeInOut,
      ),
    );

    _scaleAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween<double>(begin: 0.8, end: 1.2), weight: 50),
      TweenSequenceItem(tween: Tween<double>(begin: 1.2, end: 1), weight: 50),
    ]).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeInOut,
      ),
    );

    _glowAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween<double>(begin: 0.3, end: 1.0), weight: 50),
      TweenSequenceItem(tween: Tween<double>(begin: 1.0, end: 0.3), weight: 50),
    ]).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeInOut,
      ),
    );

    _controller.forward();
    _simulateLoading();

    Future.delayed(const Duration(seconds: 5), () {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (context) => const LoginScreen()),
      );
    });
  }

  void _simulateLoading() async {
    for (int i = 0; i <= 100; i += 10) {
      await Future.delayed(const Duration(milliseconds: 200));
      setState(() {
        _progressValue = i / 100;
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            return Container(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  colors: [
                    Colors.purpleAccent.withOpacity(_glowAnimation.value * 0.1),
                    Colors.black,
                  ],
                  center: Alignment.center,
                  radius: 2.0,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                        width: 150,
                        height: 150,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              Colors.purpleAccent.withOpacity(_glowAnimation.value),
                              Colors.cyanAccent.withOpacity(_glowAnimation.value * 0.5),
                            ],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.purpleAccent.withOpacity(_glowAnimation.value * 0.5),
                              blurRadius: 30,
                              spreadRadius: 5,
                            ),
                          ],
                        ),
                        child: Transform.scale(
                          scale: _scaleAnimation.value,
                          child: const Icon(
                            Icons.emoji_events_rounded,
                            size: 70,
                            color: Colors.black,
                          ),
                        ),
                      ),
                      Positioned(
                        child: Container(
                          width: 160,
                          height: 160,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.cyanAccent.withOpacity(_glowAnimation.value),
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 40),

                  ShaderMask(
                    shaderCallback: (bounds) {
                      return LinearGradient(
                        colors: [Colors.purpleAccent, Colors.cyanAccent],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ).createShader(bounds);
                    },
                    child: Text(
                      'CHALLENGEHUB',
                      style: TextStyle(
                        fontSize: 36,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 3,
                        shadows: [
                          Shadow(
                            color: Colors.purpleAccent,
                            blurRadius: 15,
                          ),
                          Shadow(
                            color: Colors.cyanAccent,
                            blurRadius: 10,
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 10),

                  Text(
                    'MULTIPLAYER CHALLENGE GAME',
                    style: TextStyle(
                      fontSize: 16,
                      color: Colors.cyanAccent,
                      letterSpacing: 2,
                      shadows: [
                        Shadow(
                          color: Colors.cyanAccent,
                          blurRadius: 10,
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 50),

                  Container(
                    width: 300,
                    height: 20,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.purpleAccent, width: 2),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.purpleAccent.withOpacity(0.5),
                          blurRadius: 10,
                        ),
                      ],
                    ),
                    child: Stack(
                      children: [
                        Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            color: Colors.black,
                          ),
                        ),

                        AnimatedContainer(
                          duration: Duration(milliseconds: 300),
                          width: 300 * _progressValue,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            gradient: LinearGradient(
                              colors: [Colors.purpleAccent, Colors.cyanAccent],
                              begin: Alignment.centerLeft,
                              end: Alignment.centerRight,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.cyanAccent.withOpacity(0.5),
                                blurRadius: 10,
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                        ),

                        Center(
                          child: Text(
                            'LOADING ${(_progressValue * 100).toInt()}%',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                              letterSpacing: 1,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(3, (index) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: AnimatedContainer(
                          duration: Duration(milliseconds: 500),
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.cyanAccent.withOpacity(
                              _controller.value > 0.3 + (index * 0.2) ? 1.0 : 0.3,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.cyanAccent.withOpacity(0.8),
                                blurRadius: 8,
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ),

                  const SizedBox(height: 40),

                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.purpleAccent),
                      borderRadius: BorderRadius.circular(10),
                      color: Colors.black.withOpacity(0.5),
                    ),
                    child: Text(
                      'Compete with friends in real-time challenges!',
                      style: TextStyle(
                        color: Colors.cyanAccent,
                        fontSize: 12,
                        fontStyle: FontStyle.italic,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

// ==================== MAIN APP ====================
class ChallengeHubApp extends StatelessWidget {
  const ChallengeHubApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ChallengeHub',
      debugShowCheckedModeBanner: false,
      theme: blackNeonTheme,
      home: const AuthWrapper(),
    );
  }
}

// ==================== AUTH WRAPPER ====================
class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);

    if (authProvider.isLoading) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(color: Colors.purpleAccent),
              SizedBox(height: 20),
              Text(
                'Loading your profile...',
                style: TextStyle(color: Colors.white),
              ),
            ],
          ),
        ),
      );
    }

    return authProvider.isAuthenticated ? const MainScreen() : const LoginScreen();
  }
}

// ==================== LOGIN SCREEN WITH GOOGLE AUTH ====================
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeAnimation;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(seconds: 2),
      vsync: this,
    );
    _fadeAnimation = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeIn,
      ),
    );
    _controller.forward();
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);

    return Scaffold(
      backgroundColor: Colors.black,
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                Colors.black,
                Color(0xFF1A0B2E),
                Colors.black,
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 80),

                  Center(
                    child: ShaderMask(
                      shaderCallback: (bounds) {
                        return LinearGradient(
                          colors: [Colors.purpleAccent, Colors.cyanAccent],
                        ).createShader(bounds);
                      },
                      child: const Text(
                        'CHALLENGEHUB',
                        style: TextStyle(
                          fontSize: 42,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 3,
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 10),

                  Center(
                    child: Text(
                      'MULTIPLAYER EDITION',
                      style: TextStyle(
                        fontSize: 16,
                        color: Colors.cyanAccent,
                        letterSpacing: 2,
                      ),
                    ),
                  ),

                  const SizedBox(height: 60),

                  Center(
                    child: Container(
                      width: 200,
                      height: 200,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [Colors.purpleAccent, Colors.transparent],
                        ),
                        border: Border.all(color: Colors.purpleAccent, width: 3),
                      ),
                      child: Icon(
                        Icons.emoji_events,
                        size: 100,
                        color: Colors.white,
                      ),
                    ),
                  ),

                  const SizedBox(height: 60),

                  Text(
                    'Join the Challenge',
                    style: Theme.of(context).textTheme.displayMedium,
                  ),

                  const SizedBox(height: 10),

                  Text(
                    'Compete with players worldwide in real-time challenges',
                    style: TextStyle(
                      fontSize: 16,
                      color: Colors.grey[400],
                    ),
                  ),

                  const SizedBox(height: 40),

                  if (authProvider.error != null)
                    Container(
                      padding: const EdgeInsets.all(16),
                      margin: const EdgeInsets.only(bottom: 20),
                      decoration: BoxDecoration(
                        color: Colors.red[900]!.withOpacity(0.3),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.redAccent),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.error, color: Colors.redAccent),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              authProvider.error!,
                              style: TextStyle(color: Colors.redAccent),
                            ),
                          ),
                        ],
                      ),
                    ),

                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _isLoading || authProvider.isLoading
                          ? null
                          : () => _signInWithGoogle(context),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(vertical: 18),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 4,
                      ),
                      icon: Image.asset(
                        'assets/google_logo.png',
                        height: 24,
                        width: 24,
                      ),
                      label: _isLoading || authProvider.isLoading
                          ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.black,
                        ),
                      )
                          : const Text(
                        'Continue with Google',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 20),

                  Text(
                    'By continuing, you agree to our Terms of Service and Privacy Policy',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey[500],
                    ),
                    textAlign: TextAlign.center,
                  ),

                  const SizedBox(height: 40),

                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.purpleAccent.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.purpleAccent),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Icon(Icons.people, color: Colors.cyanAccent),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Live Multiplayer',
                                style: TextStyle(
                                  color: Colors.cyanAccent,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Icon(Icons.trending_up, color: Colors.purpleAccent),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Real-time Leaderboards',
                                style: TextStyle(
                                  color: Colors.purpleAccent,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Icon(Icons.motion_photos_on, color: Colors.cyanAccent),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Motion Sensor Tracking',
                                style: TextStyle(
                                  color: Colors.cyanAccent,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _signInWithGoogle(BuildContext context) async {
    setState(() => _isLoading = true);

    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final success = await authProvider.signInWithGoogle();

    setState(() => _isLoading = false);

    if (!success && authProvider.error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(authProvider.error!),
          backgroundColor: Colors.red,
        ),
      );
    }
  }
}

// ==================== MAIN SCREEN ====================
class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> with SingleTickerProviderStateMixin {
  int _selectedIndex = 0;
  late AnimationController _animationController;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(seconds: 2),
      vsync: this,
    )..repeat(reverse: true);

    _scaleAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween<double>(begin: 1.0, end: 1.05), weight: 50),
      TweenSequenceItem(tween: Tween<double>(begin: 1.05, end: 1.0), weight: 50),
    ]).animate(_animationController);
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final challengeProvider = Provider.of<ChallengeProvider>(context);
    final groupProvider = Provider.of<GroupProvider>(context);
    final motionSensor = Provider.of<MotionSensorProvider>(context);

    return Scaffold(
      backgroundColor: Colors.black,
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          HomeScreen(
            authProvider: authProvider,
            challengeProvider: challengeProvider,
            groupProvider: groupProvider,
            motionSensor: motionSensor,
          ),
          ChallengesScreen(challengeProvider: challengeProvider),
          GroupsScreen(groupProvider: groupProvider),
          ProfileScreen(authProvider: authProvider, motionSensor: motionSensor),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Color(0xFF111111),
          border: Border(top: BorderSide(color: Colors.purpleAccent, width: 1)),
          boxShadow: [
            BoxShadow(
              color: Colors.purpleAccent.withOpacity(0.3),
              blurRadius: 20,
              spreadRadius: 1,
            ),
          ],
        ),
        child: BottomNavigationBar(
          currentIndex: _selectedIndex,
          onTap: (index) => setState(() => _selectedIndex = index),
          backgroundColor: Colors.transparent,
          selectedItemColor: Colors.cyanAccent,
          unselectedItemColor: Colors.grey[600],
          selectedLabelStyle: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 12,
            shadows: [Shadow(color: Colors.cyanAccent, blurRadius: 10)],
          ),
          type: BottomNavigationBarType.fixed,
          items: [
            BottomNavigationBarItem(
              icon: Icon(Icons.home),
              label: 'Home',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.emoji_events),
              label: 'Challenges',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.group),
              label: 'Groups',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.person),
              label: 'Profile',
            ),
          ],
        ),
      ),
    );
  }
}

// ==================== HOME SCREEN ====================
class HomeScreen extends StatelessWidget {
  final AuthProvider authProvider;
  final ChallengeProvider challengeProvider;
  final GroupProvider groupProvider;
  final MotionSensorProvider motionSensor;

  const HomeScreen({
    super.key,
    required this.authProvider,
    required this.challengeProvider,
    required this.groupProvider,
    required this.motionSensor,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Row(
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: Colors.purpleAccent,
              child: Text(
                authProvider.currentUser?.name.substring(0, 1).toUpperCase() ?? 'C',
                style: TextStyle(
                  color: Colors.black,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Welcome back,',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey[400],
                  ),
                ),
                Text(
                  authProvider.currentUser?.name.split(' ').first ?? 'Challenger',
                  style: TextStyle(
                    fontSize: 16,
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.notifications, color: Colors.purpleAccent),
            onPressed: () {},
          ),
          IconButton(
            icon: Icon(Icons.search, color: Colors.cyanAccent),
            onPressed: () {},
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          // Force refresh data
        },
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Stats Card
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF2D1B69), Color(0xFF1A0B2E)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.purpleAccent, width: 1),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.purpleAccent.withOpacity(0.3),
                      blurRadius: 20,
                      spreadRadius: 5,
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    StreamBuilder<AppUser?>(
                      stream: FirebaseService.streamUser(authProvider.currentUser!.id),
                      builder: (context, snapshot) {
                        final user = snapshot.data ?? authProvider.currentUser;
                        return CircleAvatar(
                          radius: 30,
                          backgroundColor: Colors.purpleAccent,
                          backgroundImage: user?.avatarUrl.isNotEmpty == true
                              ? CachedNetworkImageProvider(user!.avatarUrl)
                              : null,
                          child: user?.avatarUrl.isEmpty == true
                              ? Icon(Icons.person, size: 30, color: Colors.black)
                              : null,
                        );
                      },
                    ),
                    const SizedBox(width: 15),
                    Expanded(
                      child: StreamBuilder<AppUser?>(
                        stream: FirebaseService.streamUser(authProvider.currentUser!.id),
                        builder: (context, snapshot) {
                          final user = snapshot.data ?? authProvider.currentUser;
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'LEVEL ${user?.level ?? 1}',
                                style: TextStyle(
                                  color: Colors.cyanAccent,
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                user?.name ?? 'Challenger',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                '${user?.stats['totalCalories']?.toStringAsFixed(0) ?? '0'} total calories',
                                style: TextStyle(
                                  color: Colors.purpleAccent,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                    Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.purpleAccent.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.purpleAccent),
                          ),
                          child: Text(
                            '${authProvider.currentUser?.currentStreak ?? 0}🔥',
                            style: TextStyle(
                              color: Colors.purpleAccent,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.cyanAccent.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.cyanAccent),
                          ),
                          child: Text(
                            '${authProvider.currentUser?.points ?? 0} pts',
                            style: TextStyle(
                              color: Colors.cyanAccent,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // Motion Sensor Stats
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Color(0xFF111111),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.cyanAccent, width: 1),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'ACTIVE TRACKING',
                          style: TextStyle(
                            color: Colors.cyanAccent,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Switch(
                          value: motionSensor.isMonitoring,
                          onChanged: (value) {
                            if (value) {
                              motionSensor.startMonitoring();
                            } else {
                              motionSensor.stopMonitoring();
                            }
                          },
                          activeColor: Colors.cyanAccent,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _MotionStat(
                          icon: Icons.local_fire_department,
                          value: '${motionSensor.caloriesBurned.toStringAsFixed(0)}',
                          label: 'Calories',
                          color: Colors.orangeAccent,
                        ),
                        _MotionStat(
                          icon: Icons.directions_walk,
                          value: '${motionSensor.stepCount.toStringAsFixed(0)}',
                          label: 'Steps',
                          color: Colors.greenAccent,
                        ),
                        _MotionStat(
                          icon: Icons.timer,
                          value: motionSensor.isMonitoring ? 'ON' : 'OFF',
                          label: 'Status',
                          color: motionSensor.isMonitoring ? Colors.greenAccent : Colors.redAccent,
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // Active Challenges
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'LIVE CHALLENGES',
                    style: TextStyle(
                      color: Colors.purpleAccent,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.arrow_forward, color: Colors.cyanAccent),
                    onPressed: () {},
                  ),
                ],
              ),
              const SizedBox(height: 10),
              StreamBuilder<List<Challenge>>(
                stream: FirebaseService.streamChallenges(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return Center(child: CircularProgressIndicator(color: Colors.purpleAccent));
                  }

                  if (!snapshot.hasData || snapshot.data!.isEmpty) {
                    return Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: Color(0xFF111111),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.purpleAccent),
                      ),
                      child: Column(
                        children: [
                          Icon(Icons.emoji_events, color: Colors.purpleAccent, size: 50),
                          const SizedBox(height: 12),
                          Text(
                            'No active challenges',
                            style: TextStyle(color: Colors.white),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Join a group to start competing!',
                            style: TextStyle(color: Colors.grey[400], fontSize: 12),
                          ),
                        ],
                      ),
                    );
                  }

                  final activeChallenges = snapshot.data!
                      .where((c) => c.isActive && c.endDate.isAfter(DateTime.now()))
                      .toList();

                  return Column(
                    children: activeChallenges.take(3).map((challenge) {
                      return _ChallengeItem(challenge: challenge);
                    }).toList(),
                  );
                },
              ),

              const SizedBox(height: 20),

              // Your Groups
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'YOUR GROUPS',
                    style: TextStyle(
                      color: Colors.purpleAccent,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.arrow_forward, color: Colors.cyanAccent),
                    onPressed: () {},
                  ),
                ],
              ),
              const SizedBox(height: 10),
              StreamBuilder<List<Group>>(
                stream: FirebaseService.streamGroups(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return Center(child: CircularProgressIndicator(color: Colors.purpleAccent));
                  }

                  if (!snapshot.hasData || snapshot.data!.isEmpty) {
                    return Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: Color(0xFF111111),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.purpleAccent),
                      ),
                      child: Column(
                        children: [
                          Icon(Icons.group, color: Colors.purpleAccent, size: 50),
                          const SizedBox(height: 12),
                          Text(
                            'No groups yet',
                            style: TextStyle(color: Colors.white),
                          ),
                          const SizedBox(height: 8),
                          ElevatedButton(
                            onPressed: () {},
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.purpleAccent,
                              foregroundColor: Colors.black,
                            ),
                            child: Text('Discover Groups'),
                          ),
                        ],
                      ),
                    );
                  }

                  final userGroups = snapshot.data!
                      .where((group) => group.members.contains(authProvider.currentUser!.id))
                      .toList();

                  return SizedBox(
                    height: 120,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemCount: userGroups.length,
                      itemBuilder: (context, index) {
                        final group = userGroups[index];
                        return _GroupChip(group: group);
                      },
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => CreateChallengeScreen()),
          );
        },
        backgroundColor: Colors.purpleAccent,
        foregroundColor: Colors.black,
        child: Icon(Icons.add),
      ),
    );
  }
}

// ==================== CHALLENGES SCREEN ====================
class ChallengesScreen extends StatelessWidget {
  final ChallengeProvider challengeProvider;

  const ChallengesScreen({super.key, required this.challengeProvider});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text('CHALLENGES',
            style: TextStyle(color: Colors.purpleAccent, fontWeight: FontWeight.bold)),
        backgroundColor: Colors.black,
      ),
      body: StreamBuilder<List<Challenge>>(
        stream: FirebaseService.streamChallenges(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Center(child: CircularProgressIndicator(color: Colors.purpleAccent));
          }

          if (!snapshot.hasData || snapshot.data!.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.emoji_events, color: Colors.purpleAccent, size: 80),
                  const SizedBox(height: 20),
                  Text(
                    'No challenges yet',
                    style: TextStyle(color: Colors.white, fontSize: 20),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Create or join a challenge to get started!',
                    style: TextStyle(color: Colors.grey[400]),
                  ),
                ],
              ),
            );
          }

          final challengesByGroup = <String, List<Challenge>>{};
          for (var challenge in snapshot.data!) {
            if (!challengesByGroup.containsKey(challenge.groupName)) {
              challengesByGroup[challenge.groupName] = [];
            }
            challengesByGroup[challenge.groupName]!.add(challenge);
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (var entry in challengesByGroup.entries)
                _ChallengeGroupSection(
                  groupName: entry.key,
                  challenges: entry.value,
                ),
            ],
          );
        },
      ),
    );
  }
}

class _ChallengeGroupSection extends StatelessWidget {
  final String groupName;
  final List<Challenge> challenges;

  const _ChallengeGroupSection({
    required this.groupName,
    required this.challenges,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            groupName,
            style: TextStyle(
              color: Colors.cyanAccent,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 10),
          ...challenges.map((challenge) => _ChallengeItem(challenge: challenge)),
        ],
      ),
    );
  }
}

// ==================== GROUPS SCREEN ====================
class GroupsScreen extends StatelessWidget {
  final GroupProvider groupProvider;

  const GroupsScreen({super.key, required this.groupProvider});

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text('GROUPS',
            style: TextStyle(color: Colors.purpleAccent, fontWeight: FontWeight.bold)),
        backgroundColor: Colors.black,
      ),
      body: StreamBuilder<List<Group>>(
        stream: FirebaseService.streamGroups(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Center(child: CircularProgressIndicator(color: Colors.purpleAccent));
          }

          if (!snapshot.hasData) {
            return Center(child: Text('Error loading groups', style: TextStyle(color: Colors.white)));
          }

          final groups = snapshot.data!;
          final userGroups = groups
              .where((group) => group.members.contains(authProvider.currentUser!.id))
              .toList();
          final otherGroups = groups
              .where((group) => !group.members.contains(authProvider.currentUser!.id))
              .toList();

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (userGroups.isNotEmpty) ...[
                Text(
                  'YOUR GROUPS',
                  style: TextStyle(
                    color: Colors.purpleAccent,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                ...userGroups.map((group) => _GroupCard(group: group, isSubscribed: true)),
                const SizedBox(height: 30),
              ],

              Text(
                'DISCOVER GROUPS',
                style: TextStyle(
                  color: Colors.purpleAccent,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              ...otherGroups.map((group) => _GroupCard(group: group, isSubscribed: false)),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => CreateGroupScreen()),
          );
        },
        backgroundColor: Colors.purpleAccent,
        foregroundColor: Colors.black,
        child: Icon(Icons.group_add),
      ),
    );
  }
}

// ==================== PROFILE SCREEN ====================
class ProfileScreen extends StatefulWidget {
  final AuthProvider authProvider;
  final MotionSensorProvider motionSensor;

  const ProfileScreen({
    super.key,
    required this.authProvider,
    required this.motionSensor,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _isEditing = false;
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _bioController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _nameController.text = widget.authProvider.currentUser?.name ?? '';
    _bioController.text = widget.authProvider.currentUser?.bio ?? '';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text('PROFILE',
            style: TextStyle(color: Colors.purpleAccent, fontWeight: FontWeight.bold)),
        backgroundColor: Colors.black,
        actions: [
          if (!_isEditing)
            IconButton(
              icon: Icon(Icons.edit, color: Colors.cyanAccent),
              onPressed: () {
                setState(() => _isEditing = true);
              },
            ),
          IconButton(
            icon: Icon(Icons.logout, color: Colors.redAccent),
            onPressed: () => _signOut(context),
          ),
        ],
      ),
      body: StreamBuilder<AppUser?>(
        stream: FirebaseService.streamUser(widget.authProvider.currentUser!.id),
        builder: (context, snapshot) {
          final user = snapshot.data ?? widget.authProvider.currentUser;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                // Profile Card
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xFF2D1B69), Color(0xFF1A0B2E)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.purpleAccent, width: 1),
                  ),
                  child: Column(
                    children: [
                      GestureDetector(
                        onTap: _isEditing ? () => _pickImage(context) : null,
                        child: Stack(
                          children: [
                            CircleAvatar(
                              radius: 60,
                              backgroundColor: Colors.purpleAccent,
                              backgroundImage: user?.avatarUrl.isNotEmpty == true
                                  ? CachedNetworkImageProvider(user!.avatarUrl)
                                  : null,
                              child: user?.avatarUrl.isEmpty == true
                                  ? Icon(Icons.person, size: 60, color: Colors.black)
                                  : null,
                            ),
                            if (_isEditing)
                              Positioned(
                                bottom: 0,
                                right: 0,
                                child: Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: Colors.black,
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.cyanAccent),
                                  ),
                                  child: Icon(
                                    Icons.camera_alt,
                                    color: Colors.cyanAccent,
                                    size: 20,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      if (_isEditing)
                        Column(
                          children: [
                            TextField(
                              controller: _nameController,
                              style: TextStyle(color: Colors.white),
                              decoration: InputDecoration(
                                labelText: 'Name',
                                labelStyle: TextStyle(color: Colors.grey[400]),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(color: Colors.purpleAccent),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _bioController,
                              style: TextStyle(color: Colors.white),
                              maxLines: 3,
                              decoration: InputDecoration(
                                labelText: 'Bio',
                                labelStyle: TextStyle(color: Colors.grey[400]),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(color: Colors.purpleAccent),
                                ),
                              ),
                            ),
                            const SizedBox(height: 20),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                ElevatedButton(
                                  onPressed: () {
                                    setState(() => _isEditing = false);
                                  },
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.redAccent,
                                    foregroundColor: Colors.white,
                                  ),
                                  child: Text('Cancel'),
                                ),
                                ElevatedButton(
                                  onPressed: () => _updateProfile(context),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.greenAccent,
                                    foregroundColor: Colors.black,
                                  ),
                                  child: Text('Save'),
                                ),
                              ],
                            ),
                          ],
                        )
                      else
                        Column(
                          children: [
                            Text(
                              user?.name ?? 'Challenger',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 28,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              user?.email ?? '',
                              style: TextStyle(color: Colors.grey[400]),
                            ),
                            const SizedBox(height: 12),
                            if (user?.bio?.isNotEmpty == true)
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: Colors.black.withOpacity(0.3),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: Colors.purpleAccent),
                                ),
                                child: Text(
                                  user!.bio!,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: Colors.grey[300]),
                                ),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                // Stats Grid
                GridView.count(
                  shrinkWrap: true,
                  physics: NeverScrollableScrollPhysics(),
                  crossAxisCount: 3,
                  childAspectRatio: 1.0,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  children: [
                    _StatTile(
                      title: 'Level',
                      value: '${user?.level ?? 1}',
                      icon: Icons.star,
                      color: Colors.amber,
                    ),
                    _StatTile(
                      title: 'Points',
                      value: '${user?.points ?? 0}',
                      icon: Icons.emoji_events,
                      color: Colors.purpleAccent,
                    ),
                    _StatTile(
                      title: 'Streak',
                      value: '${user?.currentStreak ?? 0}',
                      icon: Icons.local_fire_department,
                      color: Colors.orangeAccent,
                    ),
                    _StatTile(
                      title: 'Calories',
                      value: '${user?.stats['totalCalories']?.toStringAsFixed(0) ?? '0'}',
                      icon: Icons.fitness_center,
                      color: Colors.greenAccent,
                    ),
                    _StatTile(
                      title: 'Challenges',
                      value: '${user?.stats['totalChallenges'] ?? 0}',
                      icon: Icons.flag,
                      color: Colors.blueAccent,
                    ),
                    _StatTile(
                      title: 'Friends',
                      value: '${user?.friends.length ?? 0}',
                      icon: Icons.people,
                      color: Colors.cyanAccent,
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                // Motion Sensor Control
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Color(0xFF111111),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.cyanAccent, width: 1),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'MOTION SENSOR',
                        style: TextStyle(
                          color: Colors.cyanAccent,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Status: ${widget.motionSensor.isMonitoring ? 'ACTIVE' : 'INACTIVE'}',
                                style: TextStyle(color: Colors.white),
                              ),
                              Text(
                                'Today: ${widget.motionSensor.caloriesBurned.toStringAsFixed(0)} calories',
                                style: TextStyle(color: Colors.purpleAccent),
                              ),
                            ],
                          ),
                          ElevatedButton(
                            onPressed: () {
                              if (widget.motionSensor.isMonitoring) {
                                widget.motionSensor.stopMonitoring();
                              } else {
                                widget.motionSensor.startMonitoring();
                              }
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: widget.motionSensor.isMonitoring
                                  ? Colors.redAccent
                                  : Colors.greenAccent,
                              foregroundColor: Colors.black,
                            ),
                            child: Text(widget.motionSensor.isMonitoring ? 'STOP' : 'START'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _pickImage(BuildContext context) async {
    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(source: ImageSource.gallery);

    if (pickedFile != null) {
      final image = File(pickedFile.path);
      await widget.authProvider.updateProfile(image: image);
    }
  }

  Future<void> _updateProfile(BuildContext context) async {
    await widget.authProvider.updateProfile(
      name: _nameController.text,
      bio: _bioController.text,
    );
    setState(() => _isEditing = false);
  }

  Future<void> _signOut(BuildContext context) async {
    await widget.authProvider.signOut();
  }
}

// ==================== CREATE GROUP SCREEN ====================
class CreateGroupScreen extends StatefulWidget {
  const CreateGroupScreen({super.key});

  @override
  State<CreateGroupScreen> createState() => _CreateGroupScreenState();
}

class _CreateGroupScreenState extends State<CreateGroupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  ChallengeType _selectedType = ChallengeType.fitness;
  bool _isPrivate = true;
  bool _isLoading = false;

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final groupProvider = Provider.of<GroupProvider>(context);

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text('CREATE GROUP',
            style: TextStyle(color: Colors.purpleAccent, fontWeight: FontWeight.bold)),
        backgroundColor: Colors.black,
        leading: IconButton(
          icon: Icon(Icons.close, color: Colors.purpleAccent),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: ListView(
            children: [
              Text(
                'Create a new group',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 20),

              TextFormField(
                controller: _nameController,
                style: TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  labelText: 'Group Name',
                  labelStyle: TextStyle(color: Colors.grey[400]),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: Colors.purpleAccent),
                  ),
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Please enter a group name';
                  }
                  return null;
                },
              ),

              const SizedBox(height: 20),

              TextFormField(
                controller: _descriptionController,
                style: TextStyle(color: Colors.white),
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: 'Description',
                  labelStyle: TextStyle(color: Colors.grey[400]),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: Colors.purpleAccent),
                  ),
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Please enter a description';
                  }
                  return null;
                },
              ),

              const SizedBox(height: 20),

              Text(
                'Challenge Type',
                style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                children: ChallengeType.values.map((type) {
                  return ChoiceChip(
                    label: Text(type.toString().split('.').last),
                    selected: _selectedType == type,
                    selectedColor: Colors.purpleAccent,
                    labelStyle: TextStyle(
                      color: _selectedType == type ? Colors.black : Colors.white,
                    ),
                    onSelected: (selected) {
                      setState(() => _selectedType = type);
                    },
                  );
                }).toList(),
              ),

              const SizedBox(height: 20),

              SwitchListTile(
                title: Text(
                  'Private Group',
                  style: TextStyle(color: Colors.white),
                ),
                subtitle: Text(
                  'Only invited members can join',
                  style: TextStyle(color: Colors.grey[400]),
                ),
                value: _isPrivate,
                activeColor: Colors.purpleAccent,
                onChanged: (value) {
                  setState(() => _isPrivate = value);
                },
              ),

              const SizedBox(height: 30),

              _isLoading
                  ? Center(child: CircularProgressIndicator(color: Colors.purpleAccent))
                  : ElevatedButton(
                onPressed: () async {
                  if (_formKey.currentState!.validate()) {
                    setState(() => _isLoading = true);

                    try {
                      final group = Group(
                        id: '',
                        name: _nameController.text,
                        description: _descriptionController.text,
                        adminId: authProvider.currentUser!.id,
                        members: [authProvider.currentUser!.id],
                        challengeType: _selectedType,
                        isPrivate: _isPrivate,
                        createdAt: DateTime.now(),
                        joinCode: _generateJoinCode(),
                        adminName: authProvider.currentUser!.name,
                        adminAvatar: authProvider.currentUser!.avatarUrl,
                      );

                      await groupProvider.createGroup(group);
                      Navigator.pop(context);
                    } catch (e) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Error creating group: $e'),
                          backgroundColor: Colors.red,
                        ),
                      );
                    }

                    setState(() => _isLoading = false);
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.purpleAccent,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  'CREATE GROUP',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _generateJoinCode() {
    final random = Random();
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    return String.fromCharCodes(
      List.generate(6, (_) => chars.codeUnitAt(random.nextInt(chars.length))),
    );
  }
}

// ==================== CREATE CHALLENGE SCREEN ====================
class CreateChallengeScreen extends StatefulWidget {
  const CreateChallengeScreen({super.key});

  @override
  State<CreateChallengeScreen> createState() => _CreateChallengeScreenState();
}

class _CreateChallengeScreenState extends State<CreateChallengeScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _goalController = TextEditingController();
  ChallengeType _selectedType = ChallengeType.fitness;
  String? _selectedGroupId;
  DateTime _startDate = DateTime.now();
  DateTime _endDate = DateTime.now().add(const Duration(days: 7));
  bool _isLoading = false;

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final challengeProvider = Provider.of<ChallengeProvider>(context);
    final groupProvider = Provider.of<GroupProvider>(context);

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text('CREATE CHALLENGE',
            style: TextStyle(color: Colors.purpleAccent, fontWeight: FontWeight.bold)),
        backgroundColor: Colors.black,
        leading: IconButton(
          icon: Icon(Icons.close, color: Colors.purpleAccent),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: ListView(
            children: [
              Text(
                'Create a new challenge',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 20),

              TextFormField(
                controller: _titleController,
                style: TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  labelText: 'Challenge Title',
                  labelStyle: TextStyle(color: Colors.grey[400]),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: Colors.purpleAccent),
                  ),
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Please enter a title';
                  }
                  return null;
                },
              ),

              const SizedBox(height: 20),

              TextFormField(
                controller: _descriptionController,
                style: TextStyle(color: Colors.white),
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: 'Description',
                  labelStyle: TextStyle(color: Colors.grey[400]),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: Colors.purpleAccent),
                  ),
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Please enter a description';
                  }
                  return null;
                },
              ),

              const SizedBox(height: 20),

              Text(
                'Challenge Type',
                style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                children: ChallengeType.values.map((type) {
                  return ChoiceChip(
                    label: Text(type.toString().split('.').last),
                    selected: _selectedType == type,
                    selectedColor: Colors.purpleAccent,
                    labelStyle: TextStyle(
                      color: _selectedType == type ? Colors.black : Colors.white,
                    ),
                    onSelected: (selected) {
                      setState(() => _selectedType = type);
                    },
                  );
                }).toList(),
              ),

              const SizedBox(height: 20),

              Text(
                'Select Group',
                style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              StreamBuilder<List<Group>>(
                stream: FirebaseService.streamGroups(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return CircularProgressIndicator(color: Colors.purpleAccent);
                  }

                  final userGroups = snapshot.data
                      ?.where((group) => group.members.contains(authProvider.currentUser!.id))
                      .toList() ?? [];

                  if (userGroups.isEmpty) {
                    return Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Color(0xFF111111),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.redAccent),
                      ),
                      child: Column(
                        children: [
                          Icon(Icons.group, color: Colors.redAccent),
                          const SizedBox(height: 8),
                          Text(
                            'You need to join a group first',
                            style: TextStyle(color: Colors.white),
                          ),
                          const SizedBox(height: 8),
                          ElevatedButton(
                            onPressed: () {
                              Navigator.pop(context);
                              Navigator.push(
                                context,
                                MaterialPageRoute(builder: (context) => GroupsScreen(groupProvider: groupProvider)),
                              );
                            },
                            child: Text('Browse Groups'),
                          ),
                        ],
                      ),
                    );
                  }

                  return DropdownButtonFormField<String>(
                    value: _selectedGroupId,
                    items: userGroups.map((group) {
                      return DropdownMenuItem(
                        value: group.id,
                        child: Text(group.name, style: TextStyle(color: Colors.white)),
                      );
                    }).toList(),
                    onChanged: (value) {
                      setState(() => _selectedGroupId = value);
                    },
                    decoration: InputDecoration(
                      labelText: 'Select Group',
                      labelStyle: TextStyle(color: Colors.grey[400]),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.purpleAccent),
                      ),
                    ),
                    validator: (value) {
                      if (value == null) {
                        return 'Please select a group';
                      }
                      return null;
                    },
                  );
                },
              ),

              const SizedBox(height: 20),

              TextFormField(
                controller: _goalController,
                style: TextStyle(color: Colors.white),
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: _getGoalLabel(),
                  labelStyle: TextStyle(color: Colors.grey[400]),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: Colors.purpleAccent),
                  ),
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Please enter a goal';
                  }
                  if (double.tryParse(value) == null) {
                    return 'Please enter a valid number';
                  }
                  return null;
                },
              ),

              const SizedBox(height: 20),

              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Start Date', style: TextStyle(color: Colors.white)),
                        const SizedBox(height: 5),
                        InkWell(
                          onTap: () => _selectDate(true),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              border: Border.all(color: Colors.purpleAccent),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '${_startDate.day}/${_startDate.month}/${_startDate.year}',
                              style: TextStyle(color: Colors.white),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('End Date', style: TextStyle(color: Colors.white)),
                        const SizedBox(height: 5),
                        InkWell(
                          onTap: () => _selectDate(false),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              border: Border.all(color: Colors.purpleAccent),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '${_endDate.day}/${_endDate.month}/${_endDate.year}',
                              style: TextStyle(color: Colors.white),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 30),

              _isLoading
                  ? Center(child: CircularProgressIndicator(color: Colors.purpleAccent))
                  : ElevatedButton(
                onPressed: () async {
                  if (_formKey.currentState!.validate()) {
                    setState(() => _isLoading = true);

                    try {
                      final selectedGroup = groupProvider.groups
                          .firstWhere((group) => group.id == _selectedGroupId);

                      final challenge = Challenge(
                        id: '',
                        groupId: _selectedGroupId!,
                        title: _titleController.text,
                        type: _selectedType,
                        description: _descriptionController.text,
                        goal: {'value': double.parse(_goalController.text), 'unit': _getGoalUnit()},
                        participants: [],
                        startDate: _startDate,
                        endDate: _endDate,
                        createdAt: DateTime.now(),
                        groupName: selectedGroup.name,
                        createdBy: authProvider.currentUser!.id,
                      );

                      await challengeProvider.createChallenge(challenge);
                      Navigator.pop(context);
                    } catch (e) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Error creating challenge: $e'),
                          backgroundColor: Colors.red,
                        ),
                      );
                    }

                    setState(() => _isLoading = false);
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.purpleAccent,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  'CREATE CHALLENGE',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _getGoalLabel() {
    switch (_selectedType) {
      case ChallengeType.fitness:
        return 'Daily Calories Goal';
      case ChallengeType.study:
        return 'Daily Questions Goal';
      case ChallengeType.custom:
        return 'Goal';
    }
  }

  String _getGoalUnit() {
    switch (_selectedType) {
      case ChallengeType.fitness:
        return 'calories';
      case ChallengeType.study:
        return 'questions';
      case ChallengeType.custom:
        return 'units';
    }
  }

  Future<void> _selectDate(bool isStartDate) async {
    final selected = await showDatePicker(
      context: context,
      initialDate: isStartDate ? _startDate : _endDate,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );

    if (selected != null) {
      setState(() {
        if (isStartDate) {
          _startDate = selected;
          if (_endDate.isBefore(_startDate)) {
            _endDate = _startDate.add(const Duration(days: 1));
          }
        } else {
          _endDate = selected;
        }
      });
    }
  }
}

// ==================== WIDGET COMPONENTS ====================
class _MotionStat extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  final Color color;

  const _MotionStat({
    required this.icon,
    required this.value,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, color: color, size: 30),
        const SizedBox(height: 8),
        Text(
          value,
          style: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          label,
          style: TextStyle(color: color, fontSize: 12),
        ),
      ],
    );
  }
}

class _GroupChip extends StatelessWidget {
  final Group group;

  const _GroupChip({required this.group});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        // Navigate to group details
      },
      child: Container(
        margin: const EdgeInsets.only(right: 12),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF2D1B69), Color(0xFF1A0B2E)],
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.purpleAccent),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.group,
              color: Colors.cyanAccent,
              size: 16,
            ),
            const SizedBox(width: 8),
            Text(
              group.name,
              style: TextStyle(color: Colors.white),
            ),
            const SizedBox(width: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.purpleAccent,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '${group.members.length}',
                style: TextStyle(color: Colors.white, fontSize: 10),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChallengeItem extends StatelessWidget {
  final Challenge challenge;

  const _ChallengeItem({required this.challenge});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        // Navigate to challenge details
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        child: Card(
          color: Color(0xFF111111),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: Colors.purpleAccent, width: 1),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      challenge.groupName,
                      style: TextStyle(
                        color: Colors.cyanAccent,
                        fontSize: 12,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.purpleAccent.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.purpleAccent),
                      ),
                      child: Text(
                        challenge.type.toString().split('.').last.toUpperCase(),
                        style: TextStyle(
                          color: Colors.purpleAccent,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  challenge.title,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  challenge.description,
                  style: TextStyle(color: Colors.grey[400]),
                ),
                const SizedBox(height: 12),
                LinearProgressIndicator(
                  value: challenge.progressPercentage,
                  backgroundColor: Colors.grey[800],
                  color: Colors.cyanAccent,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(3),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${challenge.participants.length} participants',
                      style: TextStyle(color: Colors.grey[400], fontSize: 12),
                    ),
                    Text(
                      '${challenge.daysRemaining} days left',
                      style: TextStyle(color: Colors.purpleAccent, fontSize: 12),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GroupCard extends StatelessWidget {
  final Group group;
  final bool isSubscribed;

  const _GroupCard({required this.group, required this.isSubscribed});

  @override
  Widget build(BuildContext context) {
    final groupProvider = Provider.of<GroupProvider>(context);

    return GestureDetector(
      onTap: () {
        // Navigate to group details
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        child: Card(
          color: Color(0xFF111111),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: isSubscribed ? Colors.cyanAccent : Colors.purpleAccent,
              width: 1,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: Colors.purpleAccent.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.purpleAccent),
                  ),
                  child: Icon(
                    Icons.group,
                    color: isSubscribed ? Colors.cyanAccent : Colors.purpleAccent,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        group.name,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        group.description,
                        style: TextStyle(color: Colors.grey[400], fontSize: 12),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 10,
                            backgroundColor: Colors.purpleAccent,
                            child: Text(
                              group.adminName.substring(0, 1).toUpperCase(),
                              style: TextStyle(
                                color: Colors.black,
                                fontSize: 8,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Admin: ${group.adminName}',
                            style: TextStyle(color: Colors.grey[500], fontSize: 11),
                          ),
                          const Spacer(),
                          Icon(Icons.people, size: 12, color: Colors.grey[500]),
                          const SizedBox(width: 4),
                          Text(
                            '${group.members.length}',
                            style: TextStyle(color: Colors.grey[500], fontSize: 11),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (!isSubscribed)
                  IconButton(
                    icon: Icon(Icons.group_add, color: Colors.cyanAccent),
                    onPressed: () async {
                      await groupProvider.joinGroup(group.id);
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;

  const _StatTile({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Color(0xFF111111),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            title,
            style: TextStyle(color: color, fontSize: 12),
          ),
        ],
      ),
    );
  }
}