import 'package:flutter/material.dart';
import '../services/iptv_api_client.dart';
import '../services/storage_service.dart';
import '../models/iptv_models.dart';

class AuthProvider extends ChangeNotifier {
  bool _isLoggedIn = false;
  bool _isLoading = false;
  bool _showLogin = false;
  String _activeCode = '';
  Map<String, dynamic>? _userInfo;
  String? _errorMessage;

  AuthProvider() {
    checkSavedLogin();
  }

  bool get isLoggedIn => _isLoggedIn;
  bool get isLoading => _isLoading;
  bool get showLogin => _showLogin;
  String get activeCode => _activeCode;
  Map<String, dynamic>? get userInfo => _userInfo;
  String? get errorMessage => _errorMessage;

  void setShowLogin(bool val) {
    _showLogin = val;
    notifyListeners();
  }

  Future<void> checkSavedLogin() async {
    _isLoading = true;
    notifyListeners();

    try {
      final savedCode = await StorageService.getActivationCode();
      if (savedCode != null && savedCode.isNotEmpty) {
        _activeCode = savedCode;
        _isLoggedIn = true;
        _userInfo = {'username': 'User', 'server_url': savedCode, 'status': 'Active'};
      }
    } catch (_) {}

    _isLoading = false;
    notifyListeners();
  }

  Future<bool> loginWithAccount(UserAccount account) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      if (account.sourceType == 'm3u' || account.url.startsWith('data:')) {
        if (!account.url.startsWith('data:')) {
          await IptvApiClient.verifyM3uUrl(account.url);
        }
      } else {
        await IptvApiClient.verifyServerLogin(account.url, account.username, account.password);
      }

      _activeCode = account.sourceType == 'm3u' ? account.url : '${account.url}|${account.username}|${account.password}';
      _isLoggedIn = true;
      _userInfo = {'username': account.username.isNotEmpty ? account.username : account.name, 'server_url': account.url, 'status': 'Active'};
      await StorageService.saveActivationCode(_activeCode);

      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _isLoading = false;
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  Future<bool> loginWithSavedAccount(UserAccount account) async {
    return await loginWithAccount(account);
  }

  Future<bool> loginWithCode(String code) async {
    return await loginWithAccount(UserAccount(
      name: code,
      url: code,
      username: code,
      password: code,
      sourceType: 'm3u',
    ));
  }

  void cancelLoading() {
    _isLoading = false;
    _errorMessage = null;
    notifyListeners();
  }

  Future<void> logout() async {
    _isLoggedIn = false;
    _showLogin = false;
    _activeCode = '';
    _userInfo = null;
    IptvApiClient.clearCache();
    await StorageService.removeActivationCode();
    notifyListeners();
  }
}
