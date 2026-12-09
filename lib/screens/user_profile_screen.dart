import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../providers/auth_provider.dart';
import '../services/iptv_api_client.dart';
import 'login_screen.dart';

class UserProfileScreen extends StatefulWidget {
  const UserProfileScreen({super.key});

  @override
  State<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends State<UserProfileScreen> {
  bool _isLoading = true;
  Map<String, dynamic> _serverData = {};

  @override
  void initState() {
    super.initState();
    _fetchServerProfile();
  }

  Future<void> _fetchServerProfile() async {
    setState(() => _isLoading = true);
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final code = auth.activeCode;

    try {
      if (code.contains('|')) {
        final parts = code.split('|');
        if (parts.length >= 3) {
          final h = parts[0].trim();
          final user = parts[1].trim();
          final pass = parts[2].trim();
          final url = Uri.parse('$h/player_api.php?username=$user&password=$pass');
          final response = await http.get(url, headers: IptvApiClient.defaultHeaders).timeout(const Duration(seconds: 15));
          if (response.statusCode == 200) {
            final decoded = json.decode(response.body);
            if (decoded is Map<String, dynamic> && mounted) {
              setState(() => _serverData = decoded);
            }
          }
        }
      }
    } catch (_) {}

    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);
    final userInfo = _serverData['user_info'] as Map<String, dynamic>? ?? auth.userInfo ?? {};
    final serverInfo = _serverData['server_info'] as Map<String, dynamic>? ?? {};

    final username = (userInfo['username'] ?? 'N/A').toString();
    final status = (userInfo['status'] ?? 'Active').toString();

    final expTimestamp = int.tryParse((userInfo['exp_date'] ?? '').toString()) ?? 0;
    final expDateStr = expTimestamp > 0
        ? DateTime.fromMillisecondsSinceEpoch(expTimestamp * 1000).toIso8601String().split('T').first
        : 'Unlimited';

    final remainingDays = expTimestamp > 0
        ? DateTime.fromMillisecondsSinceEpoch(expTimestamp * 1000).difference(DateTime.now()).inDays
        : 999;

    final maxConn = (userInfo['max_connections'] ?? '1').toString();
    final activeConn = (userInfo['active_cons'] ?? '0').toString();
    final isTrial = (userInfo['is_trial'] ?? '0').toString() == '1' ? 'Yes (Trial)' : 'No (Official)';

    final serverUrl = (serverInfo['url'] ?? '').toString();
    final serverPort = (serverInfo['port'] ?? '').toString();
    final serverHttpsPort = (serverInfo['https_port'] ?? '').toString();
    final protocol = (serverInfo['server_protocol'] ?? 'http').toString().toUpperCase();
    final timeNow = (serverInfo['time_now'] ?? 'N/A').toString();
    final timezone = (serverInfo['timezone'] ?? 'N/A').toString();
    final createdAt = userInfo['created_at'] != null && userInfo['created_at'].toString().isNotEmpty
        ? DateTime.fromMillisecondsSinceEpoch((int.tryParse(userInfo['created_at'].toString()) ?? 0) * 1000).toIso8601String().split('T').first
        : 'N/A';

    final formatsList = userInfo['allowed_output_formats'] as List?;
    final allowedFormats = formatsList != null && formatsList.isNotEmpty ? formatsList.join(', ') : 'ts, m3u8, mp4';

    return Scaffold(
      backgroundColor: const Color(0xFF0B0B0B),
      appBar: AppBar(
        backgroundColor: const Color(0xFF141414),
        title: const Text('User Account & Profile', style: TextStyle(color: Colors.white, fontSize: 18)),
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            tooltip: 'Refresh Info',
            onPressed: _fetchServerProfile,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFFE50914)))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Left Side Card: Profile & Quick Actions
                  Container(
                    width: 300,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: const Color(0xFF141414),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.white10),
                    ),
                    child: Column(
                      children: [
                        const CircleAvatar(
                          radius: 36,
                          backgroundColor: Color(0xFFE50914),
                          child: Icon(Icons.person, color: Colors.white, size: 45),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          username,
                          style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: status.toLowerCase() == 'active' ? Colors.green.withValues(alpha: 0.2) : Colors.red.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: status.toLowerCase() == 'active' ? Colors.green : Colors.red),
                          ),
                          child: Text(
                            status.toUpperCase(),
                            style: TextStyle(color: status.toLowerCase() == 'active' ? Colors.green : Colors.red, fontWeight: FontWeight.bold, fontSize: 11),
                          ),
                        ),
                        const SizedBox(height: 20),
                        const Divider(color: Colors.white10),
                        _buildSideMetric('Active Connections', '$activeConn / $maxConn'),
                        _buildSideMetric('Days Remaining', remainingDays > 300 ? 'Unlimited' : '$remainingDays days'),
                        const SizedBox(height: 20),

                        // Action Buttons
                        SizedBox(
                          width: double.infinity,
                          height: 40,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF3B82F6),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            onPressed: _fetchServerProfile,
                            icon: const Icon(Icons.refresh, size: 16, color: Colors.white),
                            label: const Text('Refresh Info', style: TextStyle(color: Colors.white, fontSize: 12)),
                          ),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          height: 40,
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: Colors.white54),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            onPressed: () {
                              auth.logout();
                              Navigator.of(context).pushAndRemoveUntil(
                                MaterialPageRoute<dynamic>(builder: (_) => const LoginScreen()),
                                (route) => false,
                              );
                            },
                            icon: const Icon(Icons.switch_account, size: 16, color: Colors.white),
                            label: const Text('Switch Profile', style: TextStyle(color: Colors.white, fontSize: 12)),
                          ),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          height: 40,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFE50914),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            onPressed: () {
                              auth.logout();
                              Navigator.of(context).pushAndRemoveUntil(
                                MaterialPageRoute<dynamic>(builder: (_) => const LoginScreen()),
                                (route) => false,
                              );
                            },
                            icon: const Icon(Icons.logout, size: 16, color: Colors.white),
                            label: const Text('Sign Out', style: TextStyle(color: Colors.white, fontSize: 12)),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 20),

                  // Right Side: Detailed Sections (Subscription, Server, Playback)
                  Expanded(
                    child: Column(
                      children: [
                        _buildSectionCard('Subscription Details', [
                          _buildInfoRow('Account Status', status),
                          _buildInfoRow('Expiration Date', expDateStr),
                          _buildInfoRow('Days Remaining', remainingDays > 300 ? 'Unlimited' : '$remainingDays days'),
                          _buildInfoRow('Account Type', isTrial),
                          _buildInfoRow('Connection Usage', '$activeConn of $maxConn allowed'),
                        ]),
                        const SizedBox(height: 16),
                        _buildSectionCard('Server Information', [
                          _buildInfoRow('Server URL (Host)', serverUrl.isNotEmpty ? serverUrl : auth.activeCode),
                          _buildInfoRow('Available Ports', serverPort.isNotEmpty ? 'HTTP: $serverPort / HTTPS: $serverHttpsPort' : 'N/A'),
                          _buildInfoRow('Protocol', protocol),
                          _buildInfoRow('Current Server Time', timeNow),
                          _buildInfoRow('Timezone', timezone),
                        ]),
                        const SizedBox(height: 16),
                        _buildSectionCard('Playback & Account Configuration', [
                          _buildInfoRow('Username', username),
                          _buildInfoRow('Supported Formats', allowedFormats),
                          _buildInfoRow('Account Created At', createdAt),
                        ]),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildSideMetric(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.grey, fontSize: 12)),
          Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
        ],
      ),
    );
  }

  Widget _buildSectionCard(String title, List<Widget> children) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF141414),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(color: Color(0xFF3B82F6), fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          const Divider(color: Colors.white10),
          ...children,
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.grey, fontSize: 13)),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
