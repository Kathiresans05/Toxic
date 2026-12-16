import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:expert_customer/theme/app_theme.dart';
import 'package:expert_customer/providers/auth_provider.dart';
import 'package:expert_customer/services/api_service.dart';
import 'package:expert_customer/screens/call_screen.dart';
import 'package:expert_customer/screens/wallet_screens.dart';

// Customer Full-Page Profile Details Screen
class MyProfileDetailsScreen extends StatelessWidget {
  const MyProfileDetailsScreen({super.key});

  static const Color _bgWarmPeach = Color(0xFFFEE8D1);
  static const Color _brandGreen = Color(0xFF0C4F3E);
  static const Color _darkTeal = Color(0xFF0B3543);

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final textColor = isLight ? _darkTeal : Colors.white;
    final cardBg = isLight ? Colors.white : Theme.of(context).cardColor;
    final borderColor = isLight ? const Color(0xFFEBD4BA) : Colors.white10;

    final user = Provider.of<AuthProvider>(context).user ?? {};
    final String name = (user['name'] != null && user['name'].toString().trim().isNotEmpty)
        ? user['name'].toString().trim()
        : 'ToxicFrnd Member';
    final String rawPhone =
        (user['phoneNumber'] ?? user['mobileNumber'] ?? user['mobile'] ?? '')
            .toString()
            .trim();
    final String rawEmail = (user['email'] ?? '').toString().trim();
    final bool isSyntheticEmail =
        rawEmail.endsWith('@expert.com') || rawEmail.endsWith('@toxicfrnd.app');
    final String contact = rawPhone.isNotEmpty
        ? rawPhone
        : (!isSyntheticEmail && rawEmail.isNotEmpty
              ? rawEmail
              : (isSyntheticEmail && rawEmail.contains('@')
                    ? rawEmail.split('@').first
                    : '+91 --'));

    final String rawCode = (user['referralCode'] ?? '').toString().trim();
    final String userId = (user['id'] ?? '').toString().replaceAll('-', '');
    final String inviteCode = rawCode.isNotEmpty
        ? rawCode
        : (userId.length >= 6 ? 'TF-${userId.substring(0, 6).toUpperCase()}' : 'TOXICFRND');

    final double walletBalance =
        double.tryParse(user['walletBalance']?.toString() ?? '0') ?? 0.0;
    final bool isVip = user['isVip'] == true;

    return Scaffold(
      backgroundColor: isLight ? _bgWarmPeach : Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: isLight ? _brandGreen : Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          'My Profile',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            // Hero Avatar & Name Card
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 20),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: borderColor),
                boxShadow: isLight
                    ? [
                        BoxShadow(
                          color: _brandGreen.withValues(alpha: 0.07),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : null,
              ),
              child: Column(
                children: [
                  Container(
                    width: 82,
                    height: 82,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF072B20), _brandGreen, _darkTeal],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      shape: BoxShape.circle,
                      border: Border.all(color: const Color(0xFFFFD166), width: 2.2),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      name.isNotEmpty ? name[0].toUpperCase() : 'T',
                      style: const TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    name,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: textColor,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    decoration: BoxDecoration(
                      color: isVip
                          ? const Color(0xFFFFF7E6)
                          : _brandGreen.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isVip
                            ? const Color(0xFFFFB800)
                            : _brandGreen.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Text(
                      isVip ? '👑 ToxicFrnd VIP Member' : '✓ Verified ToxicFrnd Member',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: isVip ? const Color(0xFFB45309) : _brandGreen,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // Account Information Card
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: borderColor),
                boxShadow: isLight
                    ? [
                        BoxShadow(
                          color: _brandGreen.withValues(alpha: 0.06),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : null,
              ),
              child: Column(
                children: [
                  _buildInfoTile(
                    context: context,
                    icon: Icons.person_outline_rounded,
                    label: 'Full Name',
                    value: name,
                    isLight: isLight,
                    textColor: textColor,
                  ),
                  Divider(height: 1, color: borderColor),
                  _buildInfoTile(
                    context: context,
                    icon: Icons.phone_android_rounded,
                    label: 'Mobile Number',
                    value: contact,
                    isLight: isLight,
                    textColor: textColor,
                  ),
                  Divider(height: 1, color: borderColor),
                  _buildInfoTile(
                    context: context,
                    icon: Icons.account_balance_wallet_outlined,
                    label: 'Wallet Balance',
                    value: '₹ ${walletBalance.toStringAsFixed(2)}',
                    valueColor: isLight ? _brandGreen : AppTheme.primary,
                    isLight: isLight,
                    textColor: textColor,
                    trailing: TextButton(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const WalletHomeScreen()),
                        );
                      },
                      child: Text(
                        'Recharge',
                        style: TextStyle(
                          color: isLight ? _brandGreen : AppTheme.primary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  Divider(height: 1, color: borderColor),
                  _buildInfoTile(
                    context: context,
                    icon: Icons.card_giftcard_rounded,
                    label: 'Invite Code',
                    value: inviteCode,
                    isLight: isLight,
                    textColor: textColor,
                    trailing: IconButton(
                      icon: Icon(
                        Icons.copy_rounded,
                        size: 20,
                        color: isLight ? _brandGreen : AppTheme.primary,
                      ),
                      tooltip: 'Copy Invite Code',
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: inviteCode));
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Invite code "$inviteCode" copied!')),
                          );
                        }
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoTile({
    required BuildContext context,
    required IconData icon,
    required String label,
    required String value,
    required bool isLight,
    required Color textColor,
    Color? valueColor,
    Widget? trailing,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
      leading: Container(
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          color: _brandGreen.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, size: 20, color: isLight ? _brandGreen : AppTheme.primary),
      ),
      title: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          color: isLight ? const Color(0xFF5A6D72) : Colors.grey,
          fontWeight: FontWeight.w500,
        ),
      ),
      subtitle: Text(
        value,
        style: TextStyle(
          fontSize: 15.5,
          fontWeight: FontWeight.bold,
          color: valueColor ?? textColor,
        ),
      ),
      trailing: trailing,
    );
  }
}

// Referral Program Screen
class ReferralProgramScreen extends StatelessWidget {
  const ReferralProgramScreen({super.key});

  static const Color _bgWarmPeach = Color(0xFFFEE8D1);
  static const Color _brandGreen = Color(0xFF0C4F3E);
  static const Color _darkTeal = Color(0xFF0B3543);

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final textColor = isLight ? _darkTeal : Colors.white;
    final user = Provider.of<AuthProvider>(context).user ?? {};
    final String rawCode = (user['referralCode'] ?? '').toString().trim();
    final String userId = (user['id'] ?? '').toString().replaceAll('-', '');
    final String referralCode = rawCode.isNotEmpty
        ? rawCode
        : (userId.length >= 6 ? 'TF-${userId.substring(0, 6).toUpperCase()}' : 'TOXICFRND');

    return Scaffold(
      backgroundColor: isLight ? _bgWarmPeach : Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: isLight ? _brandGreen : Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          'Refer & Earn',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          children: [
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                gradient: isLight
                    ? const LinearGradient(
                        colors: [Color(0xFF072B20), _brandGreen, _darkTeal],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      )
                    : null,
                color: isLight ? null : AppTheme.primary.withValues(alpha: 0.15),
                shape: BoxShape.circle,
                boxShadow: isLight
                    ? [
                        BoxShadow(
                          color: _brandGreen.withValues(alpha: 0.25),
                          blurRadius: 18,
                          offset: const Offset(0, 8),
                        ),
                      ]
                    : null,
              ),
              child: Icon(
                Icons.card_giftcard_rounded,
                size: 64,
                color: isLight ? const Color(0xFFFFD166) : AppTheme.primary,
              ),
            ),
            const SizedBox(height: 28),
            Text(
              'Invite Friends & Earn',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: textColor),
            ),
            const SizedBox(height: 10),
            Text(
              'Share your ToxicFrnd invite code with friends. When they join and recharge, you earn wallet rewards!',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: isLight ? const Color(0xFF5A6D72) : Colors.grey,
                fontSize: 14,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 30),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              decoration: BoxDecoration(
                color: isLight ? Colors.white : Theme.of(context).cardColor,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: isLight ? _brandGreen.withValues(alpha: 0.35) : Colors.white10,
                  width: 1.4,
                ),
                boxShadow: isLight
                    ? [
                        BoxShadow(
                          color: _brandGreen.withValues(alpha: 0.06),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : null,
              ),
              child: Column(
                children: [
                  Text(
                    'YOUR INVITE CODE',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.5,
                      color: isLight ? const Color(0xFF5A6D72) : Colors.grey,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SelectableText(
                    referralCode,
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 2.5,
                      color: isLight ? _brandGreen : AppTheme.primary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: referralCode));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Invite code "$referralCode" copied!'),
                      ),
                    );
                  }
                },
                icon: Icon(
                  Icons.copy_rounded,
                  color: isLight ? Colors.white : Colors.black,
                ),
                label: Text(
                  'Copy Invite Code',
                  style: TextStyle(
                    color: isLight ? Colors.white : Colors.black,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: isLight ? _brandGreen : AppTheme.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(30),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Notifications Screen
class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final textColor = isLight ? const Color(0xFF0B3543) : Colors.white;
    const brandGreen = Color(0xFF0C4F3E);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(title: const Text('Notifications')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: isLight ? AppTheme.lightCardBorder : Colors.white10),
            ),
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: isLight ? brandGreen : AppTheme.primary,
                child: const Icon(Icons.notifications_active_rounded, color: Colors.white),
              ),
              title: Text(
                'Welcome to ToxicFrnd!',
                style: TextStyle(fontWeight: FontWeight.bold, color: textColor),
              ),
              subtitle: Text(
                'Connect with verified creators anytime for voice & video calls.',
                style: TextStyle(color: isLight ? AppTheme.lightTextSecondary : Colors.grey),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// Favorites Screen
class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  static const Color _bgWarmPeach = Color(0xFFFEE8D1);
  static const Color _brandGreen = Color(0xFF0C4F3E);
  static const Color _darkTeal = Color(0xFF0B3543);

  bool _isLoading = true;
  Set<String> _favoriteIds = {};
  List<dynamic> _favoriteExperts = [];

  @override
  void initState() {
    super.initState();
    _loadFavorites();
  }

  Future<void> _loadFavorites() async {
    setState(() => _isLoading = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedIds = prefs.getStringList('saved_favorite_expert_ids') ?? [];
      final favSet = savedIds.toSet();
      final allExperts = await ApiService().getOnlineExperts();
      final matched = allExperts.where((e) {
        final id = (e['id'] ?? e['userId'] ?? '').toString();
        return id.isNotEmpty && favSet.contains(id);
      }).toList();

      if (!mounted) return;
      setState(() {
        _favoriteIds = favSet;
        _favoriteExperts = matched;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _removeFavorite(String expertId) async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _favoriteIds.remove(expertId);
      _favoriteExperts.removeWhere(
        (e) => (e['id'] ?? e['userId'] ?? '').toString() == expertId,
      );
    });
    final updated = _favoriteIds.toList();
    await prefs.setStringList('saved_favorite_expert_ids', updated);
    await ApiService().updateFavorites(updated);
  }

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final textColor = isLight ? _darkTeal : Colors.white;
    final cardBg = isLight ? Colors.white : Theme.of(context).cardColor;
    final borderColor = isLight ? const Color(0xFFEBD4BA) : Colors.white10;

    return Scaffold(
      backgroundColor: isLight ? _bgWarmPeach : Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: isLight ? _brandGreen : Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          'My Favorites',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ),
      body: _isLoading
          ? Center(
              child: CircularProgressIndicator(
                color: isLight ? _brandGreen : AppTheme.primary,
              ),
            )
          : _favoriteExperts.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(22),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE11D48).withValues(alpha: 0.1),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.favorite_border_rounded,
                            size: 46,
                            color: Color(0xFFE11D48),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'No Saved Favorites Yet',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: textColor,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Tap the heart icon on any expert to save them to your favorites list.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: isLight ? const Color(0xFF5A6D72) : Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  color: isLight ? _brandGreen : AppTheme.primary,
                  onRefresh: _loadFavorites,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _favoriteExperts.length,
                    itemBuilder: (context, index) {
                      final expert = _favoriteExperts[index];
                      final expertId = (expert['id'] ?? expert['userId'] ?? '').toString();
                      final name = (expert['fullName'] ?? expert['name'] ?? 'Creator').toString();
                      final headline = (expert['headline'] ?? 'Creator & Consultant').toString();
                      final avatarUrl = (expert['avatarUrl'] ?? '').toString();
                      final audioRate = double.tryParse(expert['audioRatePerMin']?.toString() ?? '5') ?? 5.0;

                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: borderColor),
                          boxShadow: isLight
                              ? [
                                  BoxShadow(
                                    color: _brandGreen.withValues(alpha: 0.06),
                                    blurRadius: 8,
                                    offset: const Offset(0, 3),
                                  ),
                                ]
                              : null,
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 26,
                              backgroundColor: _brandGreen.withValues(alpha: 0.12),
                              backgroundImage: avatarUrl.isNotEmpty ? NetworkImage(avatarUrl) : null,
                              child: avatarUrl.isEmpty
                                  ? Text(
                                      name.isNotEmpty ? name[0].toUpperCase() : 'C',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: _brandGreen,
                                        fontSize: 18,
                                      ),
                                    )
                                  : null,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: textColor,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    headline,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: isLight ? const Color(0xFF5A6D72) : Colors.grey,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => CallScreen(
                                      expertName: name,
                                      expertId: expertId,
                                      pricePerMinute: audioRate,
                                      callType: 'audio',
                                    ),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.call_rounded, color: _brandGreen),
                              tooltip: 'Call',
                            ),
                            IconButton(
                              onPressed: () => _removeFavorite(expertId),
                              icon: const Icon(Icons.favorite, color: Color(0xFFE11D48)),
                              tooltip: 'Remove Favorite',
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

// Call History Screen
class CallHistoryScreen extends StatelessWidget {
  const CallHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final textColor = isLight ? const Color(0xFF0F172A) : Colors.white;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(title: const Text('Call History')),
      body: ListView.builder(
        padding: const EdgeInsets.all(20),
        itemCount: 3,
        itemBuilder: (context, index) {
          final names = ['Sarah Jenkins', 'Rajesh Kumar', 'Sarah Jenkins'];
          final dates = ['15 July, 10:30 AM', '12 July, 05:15 PM', '10 July, 02:40 PM'];
          final durations = ['15 min', '8 min', '24 min'];
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: isLight ? AppTheme.lightCardBorder : Colors.white10),
            ),
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const CircleAvatar(child: Icon(Icons.call)),
              title: Text(names[index], style: TextStyle(fontWeight: FontWeight.bold, color: textColor)),
              subtitle: Text('$dates • $durations', style: TextStyle(color: isLight ? Colors.grey.shade600 : Colors.grey)),
            ),
          );
        },
      ),
    );
  }
}

// Ratings Screen
class RatingsScreen extends StatelessWidget {
  const RatingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final textColor = isLight ? const Color(0xFF0F172A) : Colors.white;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(title: const Text('Ratings & Reviews')),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('4.8 ⭐', style: TextStyle(fontSize: 48, fontWeight: FontWeight.bold, color: textColor)),
            const SizedBox(height: 10),
            Text('Based on 24 reviews', style: TextStyle(color: isLight ? Colors.grey.shade600 : Colors.grey)),
          ],
        ),
      ),
    );
  }
}

// Report Expert Screen
class ReportExpertScreen extends StatelessWidget {
  const ReportExpertScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final textColor = isLight ? const Color(0xFF0F172A) : Colors.white;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(title: const Text('Report Expert')),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Reason for Report', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: textColor)),
            const SizedBox(height: 15),
            TextField(
              style: TextStyle(color: textColor),
              decoration: InputDecoration(
                hintText: 'Enter reason here (e.g. Spam, Inappropriate behavior)',
                hintStyle: const TextStyle(color: Colors.grey),
                fillColor: AppTheme.cardColor,
                filled: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none),
              ),
              maxLines: 4,
            ),
            const Spacer(),
            SizedBox(
              width: double.infinity,
              height: 55,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Report submitted.')));
                },
                style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                child: const Text('Submit Report', style: TextStyle(color: Colors.white, fontSize: 16)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Settings Screen
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          ListTile(
            leading: const Icon(Icons.person),
            title: const Text('Edit Profile'),
            onTap: () {
              Navigator.push(context, MaterialPageRoute(builder: (context) => const EditProfileScreen()));
            },
          ),
          ListTile(
            leading: const Icon(Icons.help),
            title: const Text('Help Center'),
            onTap: () {
              Navigator.push(context, MaterialPageRoute(builder: (context) => const HelpCenterScreen()));
            },
          ),
          ListTile(
            leading: const Icon(Icons.question_answer),
            title: const Text('FAQ'),
            onTap: () {
              Navigator.push(context, MaterialPageRoute(builder: (context) => const FAQScreen()));
            },
          ),
          ListTile(
            leading: const Icon(Icons.lock),
            title: const Text('Privacy Policy'),
            onTap: () {
              Navigator.push(context, MaterialPageRoute(builder: (context) => const PrivacyPolicyScreen()));
            },
          ),
        ],
      ),
    );
  }
}

// Edit Profile Screen
class EditProfileScreen extends StatelessWidget {
  const EditProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('Edit Profile')),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          children: [
            const CircleAvatar(radius: 50, child: Icon(Icons.person, size: 65)),
            const SizedBox(height: 30),
            TextField(
              decoration: InputDecoration(
                labelText: 'Full Name',
                labelStyle: const TextStyle(color: Colors.grey),
                fillColor: AppTheme.cardColor,
                filled: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none),
              ),
            ),
            const Spacer(),
            SizedBox(
              width: double.infinity,
              height: 55,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(context),
                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary),
                child: const Text('Save Profile', style: TextStyle(color: Colors.white, fontSize: 16)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Help Center Screen
class HelpCenterScreen extends StatelessWidget {
  const HelpCenterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('Help Center')),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          children: [
            const Text('Need Help? Send a message to our Support Team.', style: TextStyle(fontSize: 16)),
            const SizedBox(height: 20),
            TextField(
              maxLines: 4,
              decoration: InputDecoration(
                hintText: 'Describe your issue here...',
                hintStyle: const TextStyle(color: Colors.grey),
                fillColor: AppTheme.cardColor,
                filled: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none),
              ),
            ),
            const Spacer(),
            SizedBox(
              width: double.infinity,
              height: 55,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Support ticket sent.')));
                },
                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary),
                child: const Text('Submit Ticket', style: TextStyle(color: Colors.white, fontSize: 16)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// FAQ Screen
class FAQScreen extends StatelessWidget {
  const FAQScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('FAQ')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: const [
          ExpansionTile(
            title: Text('How does billing work?', style: TextStyle(fontWeight: FontWeight.bold)),
            children: [Padding(padding: EdgeInsets.all(15), child: Text('Billing is calculated per-minute and deducted directly from your wallet balance during calls.'))],
          ),
          ExpansionTile(
            title: Text('How do I recharge my wallet?', style: TextStyle(fontWeight: FontWeight.bold)),
            children: [Padding(padding: EdgeInsets.all(15), child: Text('Go to Wallet tab and click Add Money. Select a pack and proceed to checkout.'))],
          ),
        ],
      ),
    );
  }
}

// Privacy Policy Screen
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final textColor = isLight ? const Color(0xFF0F172A) : Colors.white;
    final cardBg = isLight ? Colors.white : AppTheme.cardColor;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Safety & Privacy Policy'),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Trust Hero Card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AppTheme.primary.withValues(alpha: 0.85),
                    const Color(0xFF4338CA),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.primary.withValues(alpha: 0.25),
                    blurRadius: 15,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: const Row(
                children: [
                  CircleAvatar(
                    radius: 26,
                    backgroundColor: Colors.white24,
                    child: Icon(Icons.shield_rounded, color: Colors.white, size: 30),
                  ),
                  SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Your Privacy Comes First',
                          style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        SizedBox(height: 4),
                        Text(
                          '100% Private, Anonymous & End-to-End Encrypted communication.',
                          style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.3),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),
            Text(
              'Our Core Commitments',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: textColor),
            ),
            const SizedBox(height: 12),

            _buildPillarCard(
              context: context,
              cardBg: cardBg,
              textColor: textColor,
              icon: Icons.person_off_rounded,
              iconColor: const Color(0xFF10B981),
              title: '100% Anonymous & Private',
              desc: 'Your phone number, payment information, and personal identity are never disclosed to experts or companions. You talk in complete anonymity.',
            ),

            const SizedBox(height: 12),
            _buildPillarCard(
              context: context,
              cardBg: cardBg,
              textColor: textColor,
              icon: Icons.lock_rounded,
              iconColor: const Color(0xFFF59E0B),
              title: 'End-to-End Encrypted',
              desc: 'All real-time text chats, voice notes, and calls use secure encryption protocols. No unauthorized third parties can access your conversations.',
            ),

            const SizedBox(height: 12),
            _buildPillarCard(
              context: context,
              cardBg: cardBg,
              textColor: textColor,
              icon: Icons.videocam_off_rounded,
              iconColor: const Color(0xFFEF4444),
              title: 'Zero Call Recording Policy',
              desc: 'Live audio and video consultations are ephemeral direct WebRTC streams. We do NOT record, intercept, or save session streams on our servers.',
            ),

            const SizedBox(height: 12),
            _buildPillarCard(
              context: context,
              cardBg: cardBg,
              textColor: textColor,
              icon: Icons.verified_user_rounded,
              iconColor: const Color(0xFF3B82F6),
              title: 'Safety Controls & Community Standards',
              desc: 'We enforce a strict zero-tolerance policy for harassment or inappropriate behavior. You can block or report any account instantly.',
            ),

            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isLight ? Colors.grey.shade100 : Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: isLight ? Colors.grey.shade300 : Colors.white10),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline, size: 20, color: isLight ? Colors.grey.shade700 : Colors.grey),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'For legal or privacy queries, contact our support team at support@toxicfrnd.app',
                      style: TextStyle(color: isLight ? Colors.grey.shade700 : Colors.grey, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }

  static Widget _buildPillarCard({
    required BuildContext context,
    required Color cardBg,
    required Color textColor,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String desc,
  }) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isLight ? Colors.grey.shade200 : Colors.white.withValues(alpha: 0.06)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: iconColor, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(color: textColor, fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 4),
                Text(
                  desc,
                  style: TextStyle(
                    color: isLight ? Colors.grey.shade600 : Colors.grey.shade400,
                    fontSize: 12.5,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
