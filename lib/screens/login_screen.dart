import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../providers/auth_provider.dart';
import '../services/storage_service.dart';
import '../models/iptv_models.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  int _selectedTab = 0; // 0: Xtream, 1: M3U URL, 2: M3U Paste
  bool _obscurePassword = true;
  bool _showAddForm = false;
  String? _editingAccountId;

  final TextEditingController _profileNameController = TextEditingController(text: 'My Media');
  final TextEditingController _serverUrlController = TextEditingController(text: '');
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _m3uUrlController = TextEditingController();
  final TextEditingController _m3uPasteController = TextEditingController();

  List<UserAccount> _savedAccounts = [];
  String? _lastActiveId;

  @override
  void initState() {
    super.initState();
    _loadSavedProfiles();
  }

  Future<void> _loadSavedProfiles() async {
    final accounts = await StorageService.getSavedAccounts();
    final lastActive = await StorageService.getActivationCode();
    if (mounted) {
      setState(() {
        _savedAccounts = accounts;
        _lastActiveId = lastActive;
        if (accounts.isEmpty) {
          _showAddForm = true;
        }
      });
    }
  }

  @override
  void dispose() {
    _profileNameController.dispose();
    _serverUrlController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _m3uUrlController.dispose();
    _m3uPasteController.dispose();
    super.dispose();
  }

  Future<void> _launchOfficialWebsite() async {
    const url = 'https://jokartv.com/?lang=en';
    try {
      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not open official website.')),
          );
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open official website.')),
        );
      }
    }
  }

  Future<void> _handleLogin(AuthProvider authProvider) async {
    final profileName = _profileNameController.text.trim();
    UserAccount account;

    if (_selectedTab == 1) {
      final m3uUrl = _m3uUrlController.text.trim();
      if (m3uUrl.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please enter a valid M3U Playlist URL')),
        );
        return;
      }
      account = UserAccount(
        id: _editingAccountId,
        name: profileName.isNotEmpty ? profileName : 'M3U Playlist',
        url: m3uUrl,
        username: '',
        password: '',
        sourceType: 'm3u',
      );
    } else if (_selectedTab == 2) {
      final pasteText = _m3uPasteController.text.trim();
      if (pasteText.isEmpty || !pasteText.contains('#EXTINF')) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please paste a valid M3U playlist content')),
        );
        return;
      }
      final dataUri = 'data:text/plain;charset=utf-8,${Uri.encodeComponent(pasteText)}';
      account = UserAccount(
        id: _editingAccountId,
        name: profileName.isNotEmpty ? profileName : 'Local M3U',
        url: dataUri,
        username: '',
        password: '',
        sourceType: 'm3u',
      );
    } else {
      final serverUrl = _serverUrlController.text.trim();
      final username = _usernameController.text.trim();
      final password = _passwordController.text.trim();

      if (serverUrl.isEmpty || username.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please enter Server URL and Username')),
        );
        return;
      }

      account = UserAccount(
        id: _editingAccountId,
        name: profileName.isNotEmpty ? profileName : username,
        url: serverUrl,
        username: username,
        password: password,
        sourceType: 'xtream',
      );
    }

    final success = await authProvider.loginWithAccount(account);
    if (success) {
      await StorageService.addAccount(account);
      if (mounted) {
        // Logged in successfully, AuthGate will route to dashboard
      }
    }
  }

  Future<void> _selectAccount(AuthProvider authProvider, UserAccount account) async {
    await authProvider.loginWithSavedAccount(account);
  }

  Future<void> _deleteAccount(String accountId) async {
    await StorageService.removeAccount(accountId);
    await _loadSavedProfiles();
  }

  void _startEditing(UserAccount account) {
    setState(() {
      _editingAccountId = account.id;
      _profileNameController.text = account.name;
      if (account.sourceType == 'm3u') {
        if (account.url.startsWith('data:')) {
          _selectedTab = 2;
          try {
            final commaIdx = account.url.indexOf(',');
            if (commaIdx != -1) {
              _m3uPasteController.text = Uri.decodeComponent(account.url.substring(commaIdx + 1));
            }
          } catch (_) {
            _m3uPasteController.text = '';
          }
        } else {
          _selectedTab = 1;
          _m3uUrlController.text = account.url;
        }
      } else {
        _selectedTab = 0;
        _serverUrlController.text = account.url;
        _usernameController.text = account.username;
        _passwordController.text = account.password;
      }
      _showAddForm = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final screenWidth = MediaQuery.of(context).size.width;
    final isTabletOrDesktop = screenWidth > 600;

    return Scaffold(
      backgroundColor: const Color(0xFF0B0B0B),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(horizontal: isTabletOrDesktop ? 48 : 24, vertical: 24),
          child: Center(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 650),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // App Logo & Title
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Image.asset(
                        'smartiptv_source/app/src/main/res/drawable/app_logo.png',
                        height: 50,
                        width: 50,
                        cacheWidth: 150,
                        cacheHeight: 150,
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.high,
                        errorBuilder: (context, error, stackTrace) => const SizedBox.shrink(),
                      ),
                      const SizedBox(width: 12),
                      const Text(
                        'Jokar TV Mobile',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Saved Accounts Section at the top
                  if (_savedAccounts.isNotEmpty && !_showAddForm) ...[
                    Align(
                      alignment: Alignment.centerLeft,
                      child: const Text(
                        'Saved Accounts',
                        style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _savedAccounts.length,
                      itemBuilder: (context, index) {
                        final acc = _savedAccounts[index];
                        final isLastActive = acc.url == _lastActiveId || ('${acc.url}|${acc.username}|${acc.password}') == _lastActiveId;
                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          decoration: BoxDecoration(
                            color: const Color(0xFF141414),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: isLastActive ? const Color(0xFFE50914) : Colors.white10, width: isLastActive ? 2 : 1),
                          ),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            leading: const CircleAvatar(
                              backgroundColor: Color(0xFF1F1F1F),
                              child: Icon(Icons.person, color: Color(0xFFE50914)),
                            ),
                            title: Text(
                              acc.name,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                            subtitle: Text(
                              acc.sourceType == 'm3u' ? 'M3U Playlist' : 'Xtream: ${acc.url}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.grey, fontSize: 12),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFFE50914),
                                    minimumSize: const Size(80, 36),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                  ),
                                  onPressed: authProvider.isLoading ? null : () => _selectAccount(authProvider, acc),
                                  child: const Text('Connect', style: TextStyle(color: Colors.white, fontSize: 12)),
                                ),
                                const SizedBox(width: 8),
                                IconButton(
                                  icon: const Icon(Icons.edit, color: Colors.white54, size: 20),
                                  onPressed: () => _startEditing(acc),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete, color: Colors.redAccent, size: 20),
                                  onPressed: () => _deleteAccount(acc.id),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 45,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Color(0xFFE50914)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: () {
                          setState(() {
                            _editingAccountId = null;
                            _profileNameController.text = 'My Media';
                            _serverUrlController.clear();
                            _usernameController.clear();
                            _passwordController.clear();
                            _m3uUrlController.clear();
                            _m3uPasteController.clear();
                            _showAddForm = true;
                          });
                        },
                        icon: const Icon(Icons.add, color: Color(0xFFE50914)),
                        label: const Text('Add New Account', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],

                  // Add / Edit Account Form
                  if (_showAddForm) ...[
                    if (_savedAccounts.isNotEmpty) ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Account Details',
                            style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                          TextButton(
                            onPressed: () => setState(() => _showAddForm = false),
                            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                    ],

                    // Source Type Tabs (Xtream, M3U URL, M3U Paste)
                    Container(
                      height: 45,
                      decoration: BoxDecoration(
                        color: const Color(0xFF141414),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.white10),
                      ),
                      child: Row(
                        children: [
                          Expanded(child: _buildTabButton(0, 'Xtream API')),
                          Expanded(child: _buildTabButton(1, 'M3U URL')),
                          Expanded(child: _buildTabButton(2, 'M3U Paste')),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Profile Name
                    TextField(
                      controller: _profileNameController,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        labelText: 'Profile Name',
                        labelStyle: const TextStyle(color: Colors.grey),
                        filled: true,
                        fillColor: const Color(0xFF141414),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Tab Content
                    if (_selectedTab == 0) ...[
                      TextField(
                        controller: _serverUrlController,
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          labelText: 'Server URL (e.g. http://provider.com:8080)',
                          labelStyle: const TextStyle(color: Colors.grey),
                          filled: true,
                          fillColor: const Color(0xFF141414),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _usernameController,
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          labelText: 'Username',
                          labelStyle: const TextStyle(color: Colors.grey),
                          filled: true,
                          fillColor: const Color(0xFF141414),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _passwordController,
                        obscureText: _obscurePassword,
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          labelText: 'Password',
                          labelStyle: const TextStyle(color: Colors.grey),
                          filled: true,
                          fillColor: const Color(0xFF141414),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                          suffixIcon: IconButton(
                            icon: Icon(_obscurePassword ? Icons.visibility_off : Icons.visibility, color: Colors.grey),
                            onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                          ),
                        ),
                      ),
                    ] else if (_selectedTab == 1) ...[
                      TextField(
                        controller: _m3uUrlController,
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          labelText: 'M3U Playlist URL',
                          labelStyle: const TextStyle(color: Colors.grey),
                          filled: true,
                          fillColor: const Color(0xFF141414),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                        ),
                      ),
                    ] else ...[
                      TextField(
                        controller: _m3uPasteController,
                        maxLines: 5,
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          labelText: 'Paste M3U Playlist Content (#EXTINF...)',
                          labelStyle: const TextStyle(color: Colors.grey),
                          filled: true,
                          fillColor: const Color(0xFF141414),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                          contentPadding: const EdgeInsets.all(12),
                        ),
                      ),
                    ],
                  ],
                  const SizedBox(height: 20),

                  // Error Message & Retry
                  if (authProvider.errorMessage != null)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: Colors.red.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.redAccent),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            authProvider.errorMessage!,
                            style: const TextStyle(color: Colors.redAccent, fontSize: 13, height: 1.4),
                          ),
                          const SizedBox(height: 10),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFE50914), minimumSize: const Size(110, 36)),
                            onPressed: authProvider.isLoading ? null : () => _handleLogin(authProvider),
                            child: const Text('Retry', style: TextStyle(color: Colors.white, fontSize: 13)),
                          ),
                        ],
                      ),
                    ),

                  // Submit & Cancel Buttons
                  if (_showAddForm) ...[
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 50,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFE50914),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                              onPressed: authProvider.isLoading ? null : () => _handleLogin(authProvider),
                              child: authProvider.isLoading
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                    )
                                  : Text(
                                      _editingAccountId != null ? 'Update & Connect' : 'Save & Connect',
                                      style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                                    ),
                            ),
                          ),
                        ),
                        if (authProvider.isLoading) ...[
                          const SizedBox(width: 12),
                          SizedBox(
                            height: 50,
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                side: const BorderSide(color: Colors.white54),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                padding: const EdgeInsets.symmetric(horizontal: 20),
                              ),
                              onPressed: () => authProvider.cancelLoading(),
                              child: const Text('Cancel', style: TextStyle(color: Colors.white, fontSize: 14)),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],

                  // Promotional Service Section
                  const SizedBox(height: 24),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF141414),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Official Information & Support',
                          style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Visit our official portal for documentation, user guides, and customer support resources.',
                          style: TextStyle(color: Colors.grey, fontSize: 12),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 38,
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: Color(0xFF3B82F6)),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            onPressed: () => _launchOfficialWebsite(),
                            icon: const Icon(Icons.language, size: 16, color: Color(0xFF3B82F6)),
                            label: const Text('Visit Official Website', style: TextStyle(color: Color(0xFF3B82F6), fontSize: 12, fontWeight: FontWeight.bold)),
                          ),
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

  Widget _buildTabButton(int index, String label) {
    final isSelected = _selectedTab == index;
    return InkWell(
      onTap: () => setState(() => _selectedTab = index),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFE50914) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : Colors.grey,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}
