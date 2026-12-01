// Мирум доступ: главное окно по нашему дизайну (design/prototype/Main.dc.html).
// Подключается к desktop_home_page.dart как part-файл (см. client/build/patch.sh),
// поэтому все импорты берутся из него. Стандартная правая панель RustDesk
// (избранное, адресная книга, поиск в сети) не удалена, а просто не показывается.
part of 'desktop_home_page.dart';

const _mBg = Color(0xFF060A0D);
const _mPanel = Color(0xFF10171D);
const _mLine = Color(0xFF1C252D);
const _mField = Color(0xFF0B1116);
const _mFieldLine = Color(0xFF26313B);
const _mText = Color(0xFFF2F4F5);
const _mMuted = Color(0xFF9AA6B0);
const _mDim = Color(0xFF8B97A1);
const _mRed = Color(0xFFC8373B);
const _mGreen = Color(0xFF3ECF7A);

bool _mirumSized = false;

extension MirumHome on _DesktopHomePageState {
  Widget buildMirumHome(BuildContext context) {
    // Компактное окно, как в прототипе. Размер задаём один раз за запуск.
    if (!_mirumSized) {
      _mirumSized = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        try {
          await windowManager.setSize(const Size(420, 720));
        } catch (_) {}
      });
    }
    return Container(
      color: _mBg,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Spacer(),
                _MirumIconButton(
                  icon: Icons.settings_outlined,
                  tooltip: 'Настройки',
                  onTap: () async {
                    // Настройкам RustDesk нужно широкое окно
                    try {
                      await windowManager.setSize(const Size(900, 680));
                    } catch (_) {}
                    DesktopSettingPage.switch2page(SettingsTabKey.general);
                  },
                ),
              ],
            ),
            Center(child: loadLogo()),
            const SizedBox(height: 20),
            _mirumIdCard(context),
            const SizedBox(height: 12),
            FutureBuilder<Widget>(
              future: Future.value(
                  Obx(() => buildHelpCards(stateGlobal.updateUrl.value))),
              builder: (_, data) => data.hasData
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: data.data!,
                    )
                  : const SizedBox.shrink(),
            ),
            const SizedBox(height: 12),
            if (!bind.isIncomingOnly()) const _MirumConnect(),
            const SizedBox(height: 20),
            if (!bind.isIncomingOnly()) const _MirumRecent(),
          ],
        ),
      ),
    );
  }

  Widget _mirumIdCard(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: gFFI.serverModel,
      child: Consumer<ServerModel>(builder: (context, model, child) {
        final showOneTime = model.approveMode != 'click' &&
            model.verificationMethod != kUsePermanentPassword;
        return Container(
          decoration: BoxDecoration(
            color: _mPanel,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _mLine),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Column(
            children: [
              _mirumValueRow(
                label: 'Мой ID',
                value: model.serverId.text,
                big: true,
                actions: [
                  _MirumCopyButton(text: model.serverId.text),
                ],
              ),
              if (showOneTime) const Divider(height: 1, color: _mLine),
              if (showOneTime)
                _mirumValueRow(
                  label: 'Временный пароль',
                  value: model.serverPasswd.text,
                  hint: 'Меняется после каждого сеанса',
                  actions: [
                    _MirumIconButton(
                      icon: Icons.refresh,
                      tooltip: 'Новый пароль',
                      onTap: () => bind.mainUpdateTemporaryPassword(),
                    ),
                    _MirumCopyButton(text: model.serverPasswd.text),
                  ],
                ),
            ],
          ),
        );
      }),
    );
  }

  Widget _mirumValueRow(
      {required String label,
      required String value,
      String? hint,
      bool big = false,
      required List<Widget> actions}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: const TextStyle(fontSize: 12, color: _mMuted)),
                const SizedBox(height: 4),
                SelectableText(value,
                    style: TextStyle(
                        fontSize: big ? 26 : 20,
                        fontWeight: FontWeight.w700,
                        letterSpacing: big ? 1 : 2,
                        color: _mText)),
                if (hint != null) ...[
                  const SizedBox(height: 4),
                  Text(hint,
                      style: const TextStyle(fontSize: 12, color: _mDim)),
                ],
              ],
            ),
          ),
          ...actions,
        ],
      ),
    );
  }
}

class _MirumIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final Color? color;
  const _MirumIconButton(
      {required this.icon,
      required this.tooltip,
      required this.onTap,
      this.color});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: SizedBox(
          width: 36,
          height: 36,
          child: Icon(icon, size: 18, color: color ?? _mMuted),
        ),
      ),
    );
  }
}

class _MirumCopyButton extends StatefulWidget {
  final String text;
  const _MirumCopyButton({required this.text});

  @override
  State<_MirumCopyButton> createState() => _MirumCopyButtonState();
}

class _MirumCopyButtonState extends State<_MirumCopyButton> {
  bool _done = false;

  @override
  Widget build(BuildContext context) {
    return _MirumIconButton(
      icon: _done ? Icons.check : Icons.copy_outlined,
      color: _done ? _mGreen : null,
      tooltip: 'Скопировать',
      onTap: () {
        Clipboard.setData(ClipboardData(text: widget.text));
        setState(() => _done = true);
        Future.delayed(const Duration(milliseconds: 1200), () {
          if (mounted) setState(() => _done = false);
        });
      },
    );
  }
}

InputDecoration _mirumInput(String hint) => InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: _mDim),
      filled: true,
      fillColor: _mField,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _mFieldLine)),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _mRed)),
    );

ButtonStyle _mirumButton() => ElevatedButton.styleFrom(
      backgroundColor: _mRed,
      foregroundColor: Colors.white,
      minimumSize: const Size.fromHeight(44),
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
    );

class _MirumConnect extends StatefulWidget {
  const _MirumConnect();

  @override
  State<_MirumConnect> createState() => _MirumConnectState();
}

class _MirumConnectState extends State<_MirumConnect> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _go() {
    final id = _ctrl.text.replaceAll(' ', '').trim();
    if (id.isEmpty) return;
    connect(context, id);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Подключиться к компьютеру',
            style: TextStyle(fontSize: 13, color: _mMuted)),
        const SizedBox(height: 8),
        TextField(
          controller: _ctrl,
          style: const TextStyle(
              fontSize: 16, letterSpacing: 1, color: _mText),
          decoration: _mirumInput('Введи ID'),
          onSubmitted: (_) => _go(),
        ),
        const SizedBox(height: 10),
        ElevatedButton(
            style: _mirumButton(), onPressed: _go, child: const Text('Подключиться')),
      ],
    );
  }
}

class _MirumRecent extends StatefulWidget {
  const _MirumRecent();

  @override
  State<_MirumRecent> createState() => _MirumRecentState();
}

class _MirumRecentState extends State<_MirumRecent> {
  Timer? _onlineTimer;

  @override
  void initState() {
    super.initState();
    bind.mainLoadRecentPeers();
    _onlineTimer = Timer.periodic(const Duration(seconds: 20), (_) => _query());
    Future.delayed(const Duration(seconds: 2), _query);
  }

  void _query() {
    final ids = gFFI.recentPeersModel.peers.map((p) => p.id).toList();
    if (ids.isNotEmpty) bind.queryOnlines(ids: ids);
  }

  @override
  void dispose() {
    _onlineTimer?.cancel();
    super.dispose();
  }

  String _name(Peer p) {
    if (p.alias.isNotEmpty) return p.alias;
    if (p.hostname.isNotEmpty) return p.hostname;
    return formatID(p.id);
  }

  Future<void> _rename(Peer p) async {
    final ctrl = TextEditingController(text: _name(p));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _mPanel,
        title: const Text('Название компьютера',
            style: TextStyle(fontSize: 16, color: _mText)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: const TextStyle(color: _mText),
          decoration: _mirumInput('Например, Комп на работе'),
          onSubmitted: (_) => Navigator.of(ctx).pop(true),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Отмена', style: TextStyle(color: _mMuted))),
          ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: _mRed, foregroundColor: Colors.white),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Сохранить')),
        ],
      ),
    );
    if (ok == true) {
      await bind.mainSetPeerAlias(id: p.id, alias: ctrl.text.trim());
      bind.mainLoadRecentPeers();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: gFFI.recentPeersModel,
      child: Consumer<Peers>(builder: (context, model, child) {
        final peers = model.peers;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Мои компьютеры',
                style: TextStyle(fontSize: 13, color: _mMuted)),
            const SizedBox(height: 8),
            if (peers.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text(
                    'Здесь появятся компьютеры, к которым ты подключался',
                    style: TextStyle(fontSize: 13, color: _mDim)),
              ),
            for (final p in peers) _row(p),
          ],
        );
      }),
    );
  }

  Widget _row(Peer p) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: _mPanel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _mLine),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => connect(context, p.id),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
          child: Row(
            children: [
              const Icon(Icons.desktop_windows_outlined,
                  size: 18, color: _mMuted),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_name(p),
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: _mText)),
                    const SizedBox(height: 2),
                    Text(formatID(p.id),
                        style: const TextStyle(fontSize: 12, color: _mDim)),
                  ],
                ),
              ),
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: p.online ? _mGreen : const Color(0xFF4A5660)),
              ),
              PopupMenuButton<String>(
                tooltip: 'Действия',
                color: _mPanel,
                icon: const Icon(Icons.more_horiz, size: 18, color: _mMuted),
                onSelected: (v) async {
                  if (v == 'rename') {
                    await _rename(p);
                  } else if (v == 'forget') {
                    await bind.mainForgetPassword(id: p.id);
                    showToast('Пароль забыт');
                  } else if (v == 'remove') {
                    await bind.mainRemovePeer(id: p.id);
                    bind.mainLoadRecentPeers();
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'rename', child: Text('Переименовать')),
                  PopupMenuItem(value: 'forget', child: Text('Забыть пароль')),
                  PopupMenuItem(value: 'remove', child: Text('Удалить')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
