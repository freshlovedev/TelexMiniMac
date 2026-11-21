import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'controller.dart';
import 'widgets.dart';

/// First-run onboarding for AppImage and Debian installs. The native runner
/// handles only a bundled, fixed-script per-user installation. TelexMini never
/// selects the active desktop input source or requests sudo from this screen.
class LinuxSetupCard extends StatefulWidget {
  const LinuxSetupCard({super.key, required this.controller});
  final AppController controller;

  @override
  State<LinuxSetupCard> createState() => _LinuxSetupCardState();
}

class _LinuxSetupCardState extends State<LinuxSetupCard> {
  static const _channel = MethodChannel('com.telexmini/control');
  Map<Object?, Object?>? _status;
  String? _error;
  bool _busy = false;

  bool get _installed => _status?['installed'] == true;
  bool get _canInstall => _status?['canInstall'] == true;
  String get _backend => (_status?['backend'] as String?) ?? 'Unknown';

  @override
  void initState() {
    super.initState();
    if (Platform.isLinux) _refresh();
  }

  Future<void> _refresh() async {
    try {
      final data = await _channel.invokeMapMethod<Object?, Object?>('linuxSetupStatus');
      if (!mounted) return;
      setState(() {
        _status = data;
        _error = null;
      });
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message ?? e.code);
    } on MissingPluginException {
      if (!mounted) return;
      setState(() => _error = widget.controller.t(
            'Chưa kết nối bộ cài Linux.',
            'Linux setup service is unavailable.',
          ));
    }
  }

  Future<void> _install() async {
    if (!_canInstall || _busy) return;
    final controller = widget.controller;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(controller.t(
          'Thiết lập bộ gõ TelexMini', 'Set up TelexMini input source',
        )),
        content: Text(controller.t(
          'TelexMini sẽ cài engine IBus/Fcitx5 vào thư mục người dùng (~/.local) và tạo icon khi chạy từ AppImage. Không cần sudo và không tự đổi bộ gõ. Với Fcitx5, mở Fcitx5 Configuration để thêm TelexMini; với IBus, mở Keyboard → Input Sources.',
          'TelexMini installs the input engine into your user directory (~/.local), with a launcher from AppImage. No sudo or automatic keyboard selection. For Fcitx5, add TelexMini in Fcitx5 Configuration; for IBus, use Keyboard → Input Sources.',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(controller.t('Huỷ', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(controller.t('Cài cho tài khoản này', 'Install for this user')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await _channel.invokeMapMethod<Object?, Object?>('linuxInstallInput');
      if (!mounted) return;
      setState(() => _status = result);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(controller.t(
          'Đã cài engine. Nếu dùng Fcitx5, mở Fcitx5 Configuration → Add Input Method rồi tìm TelexMini. Nếu chưa thấy, khởi động lại Fcitx5.',
          'Engine installed. For Fcitx5, open Fcitx5 Configuration → Add Input Method and find TelexMini. Restart Fcitx5 if it has not loaded the new addon.',
        )),
      ));
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message ?? e.code);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openSettings() async {
    try {
      await _channel.invokeMethod<void>('linuxOpenInputSettings');
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message ?? e.code);
    }
  }

  Future<void> _restartFcitx() async {
    if (_busy || !_installed || _backend != 'Fcitx5') return;
    final c = widget.controller;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(c.t('Khởi động lại Fcitx5', 'Restart Fcitx5')),
        content: Text(c.t(
          'Thao tác này giúp Fcitx5 nạp engine TelexMini vừa cài. Từ đang gõ dở có thể bị huỷ, nhưng danh sách bộ gõ sẽ được giữ lại.',
          'This reloads the newly installed TelexMini engine. An unfinished word may be interrupted, but your input method list is preserved.',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(c.t('Huỷ', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(c.t('Khởi động lại', 'Restart')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() { _busy = true; _error = null; });
    try {
      await _channel.invokeMethod<void>('linuxRestartFcitx5');
      await Future<void>.delayed(const Duration(seconds: 2));
      if (!mounted) return;
      await _refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(c.t(
          'Fcitx5 đã khởi động lại. Hãy thử gõ tiếng Việt trong Text Editor, rồi Firefox.',
          'Fcitx5 restarted. Test Vietnamese typing in Text Editor, then Firefox.',
        )),
      ));
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message ?? e.code);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!Platform.isLinux) return const SizedBox.shrink();
    final c = widget.controller;
    final backend = _backend;
    return SurfaceCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(_installed ? Icons.verified_rounded : Icons.keyboard_alt_outlined,
                 color: _installed ? const Color(0xFF009189) : Theme.of(context).colorScheme.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(c.t('Thiết lập bộ gõ Linux', 'Linux input source setup'),
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            ),
            if (_installed)
              Text(c.t('Đã cài engine', 'Engine installed'),
                style: const TextStyle(color: Color(0xFF009189), fontWeight: FontWeight.w600)),
          ]),
          const SizedBox(height: 10),
          Text(
            _status == null
                ? c.t('Đang kiểm tra IBus / Fcitx5...', 'Checking IBus / Fcitx5...')
                : _installed
                  ? c.t(
                      'File engine đã được cài. Nếu hệ thống đang chạy Fcitx5, hãy thêm TelexMini trong Fcitx5 Configuration, không phải danh sách bàn phím của GNOME.',
                      'Engine files are installed. If Fcitx5 is running, add TelexMini in Fcitx5 Configuration, not GNOME Keyboard Input Sources.',
                    )
                  : c.t(
                      'Mở ứng dụng được ngay, nhưng để gõ tiếng Việt trong các ứng dụng khác, cần cài engine theo tài khoản và bật nguồn nhập liệu trong hệ thống.',
                      'The app opens immediately, but typing Vietnamese in other apps requires installing the per-user engine and enabling it in your desktop input sources.',
                    ),
            style: const TextStyle(fontSize: 12.5),
          ),
          const SizedBox(height: 6),
          Text(c.t('Hệ thống nhập liệu: $backend', 'Input framework: $backend'),
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12)),
          if (_status != null) ...[
            const SizedBox(height: 4),
            Text(_status?['systemPackage'] == true
                ? c.t('Ứng dụng đang chạy: gói Ubuntu DEB', 'Running application: Ubuntu DEB')
                : c.t('Ứng dụng đang chạy: bản Portable/AppImage', 'Running application: Portable/AppImage'),
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12)),
          ],
          if (_installed && _status?['engineMatches'] == false) ...[
            const SizedBox(height: 6),
            Text(c.t(
              'Engine đang cài khác với bản ứng dụng này. Nhấn Cài đặt lại engine, sau đó khởi động lại Fcitx5.',
              'Installed input engine does not match this app. Repair the engine and restart Fcitx5.',
            ), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.error)),
          ],
          if (_status?['systemPackageInstalled'] == true &&
              _status?['systemPackage'] == false) ...[
            const SizedBox(height: 6),
            Text(c.t(
              'Đã cài bản DEB nhưng đang mở bản Portable cũ. Hãy khởi chạy TelexMini từ gói DEB.',
              'The DEB package is installed, but an older Portable app is open. Launch the DEB version instead.',
            ), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.error)),
          ],
          if (_error != null) ...[
            const SizedBox(height: 9),
            Text(_error!, style: TextStyle(
              color: Theme.of(context).colorScheme.error, fontSize: 12)),
          ],
          const SizedBox(height: 12),
          Wrap(spacing: 10, runSpacing: 8, children: [
            FilledButton.icon(
              onPressed: _busy || !_canInstall || backend == 'Unavailable' ? null : _install,
              icon: _busy
                  ? const SizedBox(width: 15, height: 15,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : Icon(_installed ? Icons.build_outlined : Icons.download_done_rounded),
              label: Text(_installed
                  ? c.t('Cài đặt lại engine', 'Repair input engine')
                  : c.t('Cài bộ gõ cho tài khoản', 'Install input engine')),
            ),
            OutlinedButton.icon(
              onPressed: _installed && !_busy ? _openSettings : null,
              icon: const Icon(Icons.settings_outlined),
              label: Text(backend == 'Fcitx5'
                  ? c.t('Mở Fcitx5 Configuration', 'Open Fcitx5 Configuration')
                  : c.t('Mở Input Sources', 'Open Input Sources')),
            ),
            if (_installed && backend == 'Fcitx5')
              OutlinedButton.icon(
                onPressed: _busy ? null : _restartFcitx,
                icon: const Icon(Icons.restart_alt_rounded),
                label: Text(c.t('Khởi động lại Fcitx5', 'Restart Fcitx5')),
              ),
            TextButton.icon(
              onPressed: _busy ? null : _refresh,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(c.t('Kiểm tra lại', 'Recheck')),
            ),
          ]),
          if (!_canInstall && _installed)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(c.t(
                'Muốn sửa/cài lại, mở file AppImage gốc hoặc bản .deb mới.',
                'To repair or update, reopen the original AppImage or a new .deb.',
              ), style: const TextStyle(fontSize: 12)),
            ),
          if (backend == 'Unavailable')
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(c.t(
                'Chưa tìm thấy IBus hoặc Fcitx5. Hãy cài một trong hai qua trình quản lý phần mềm Ubuntu trước.',
                'Neither IBus nor Fcitx5 was found. Install one via your distribution software manager.',
              ), style: const TextStyle(fontSize: 12)),
            ),
        ],
      ),
    );
  }
}
