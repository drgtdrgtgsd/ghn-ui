// SPDX-License-Identifier: LicenseRef-MITNC-1.0-GHN

import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:ghn_ui/ghn_ui.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:soft_edge_blur/soft_edge_blur.dart';

import 'main.dart' show GhnDemoPrefs;

/// GHN UI 演示应用：
/// - 首次打开直接进入 3 步式 3D 水晶主题向导；
/// - 全中文、简洁克制的原生分组布局，集中展示全部流体玻璃与动效组件。
class ShowcaseHomePage extends StatefulWidget {
  const ShowcaseHomePage({
    super.key,
    this.initialShowOnboarding = false,
    this.initialThemeId = 'default',
  });

  final bool initialShowOnboarding;
  final String initialThemeId;

  @override
  State<ShowcaseHomePage> createState() => _ShowcaseHomePageState();
}

class _ShowcaseHomePageState extends State<ShowcaseHomePage> {
  int _tabIndex = 0;
  late String _activeThemeId;
  late bool _showOnboarding;
  bool _onboardingOpaque = false;

  // 控件页状态
  String _sortMode = '按时间';
  String _refreshMode = '高帧率';
  bool _hapticsEnabled = true;
  bool _showOpticalBackdrop = false;
  double _volumeVal = 0.64;
  double _brightnessVal = 0.38;
  int _blurStatusIdx = 0;
  ThinkingOrbMode _orbMode = ThinkingOrbMode.thinking;

  // 玻璃页状态
  double _glassThickness = 32.0;
  bool _isPlaying = true;
  int _pillTab = 0;

  static const List<String> _kBlurStatusLabels = <String>[
    '待命中',
    '连接中',
    '已同步',
    '已完成',
  ];

  @override
  void initState() {
    super.initState();
    _activeThemeId = widget.initialThemeId == 'aurora' ? 'aurora' : 'default';
    _showOnboarding = widget.initialShowOnboarding;
    _onboardingOpaque = widget.initialShowOnboarding;
  }

  bool get _isAurora => _activeThemeId == 'aurora';

  Color get _bgColor => _isAurora ? const Color(0xFF0E122D) : Colors.black;

  Color get _cardColor =>
      _isAurora ? const Color(0xFF1A204C) : const Color(0xFF1C1C1E);

  Color get _accentColor =>
      _isAurora ? const Color(0xFFFF5D8F) : const Color(0xFF0A84FF);

  void _setTheme(String themeId, {bool persist = true}) {
    final normalized = themeId == 'aurora' ? 'aurora' : 'default';
    setState(() => _activeThemeId = normalized);
    if (persist) {
      GhnDemoPrefs.save(seenOnboarding: true, themeId: normalized);
    }
  }

  void _openOnboarding() {
    setState(() {
      _showOnboarding = true;
      _onboardingOpaque = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final bool mainActive = !(_showOnboarding && _onboardingOpaque);

    final Widget scaffold = GlassBackdropScope(
      child: Scaffold(
        extendBody: true,
        backgroundColor: _bgColor,
        body: IndexedStack(
          index: _tabIndex,
          children: [
            TickerMode(
              enabled: mainActive && _tabIndex == 0,
              child: _buildControlsTab(),
            ),
            TickerMode(
              enabled: mainActive && _tabIndex == 1,
              child: _buildGlassTab(),
            ),
            TickerMode(
              enabled: mainActive && _tabIndex == 2,
              child: _buildOverlaysTab(),
            ),
            TickerMode(
              enabled: mainActive && _tabIndex == 3,
              child: _buildAppearanceTab(),
            ),
          ],
        ),
        bottomNavigationBar: OriginLiquidDock(
          selectedIndex: _tabIndex,
          isDark: true,
          onTabSelected: (i) => setState(() => _tabIndex = i),
          tabs: const [
            OriginLiquidDockTab(
              icon: Icon(CupertinoIcons.slider_horizontal_3),
              activeIcon: Icon(CupertinoIcons.slider_horizontal_3),
              label: '控件',
            ),
            OriginLiquidDockTab(
              icon: Icon(CupertinoIcons.drop),
              activeIcon: Icon(CupertinoIcons.drop_fill),
              label: '玻璃',
            ),
            OriginLiquidDockTab(
              icon: Icon(CupertinoIcons.layers),
              activeIcon: Icon(CupertinoIcons.layers_fill),
              label: '浮层',
            ),
            OriginLiquidDockTab(
              icon: Icon(CupertinoIcons.paintbrush),
              activeIcon: Icon(CupertinoIcons.paintbrush_fill),
              label: '外观',
            ),
          ],
        ),
      ),
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          ignoring: _showOnboarding,
          child: TickerMode(
            enabled: mainActive,
            child: scaffold,
          ),
        ),
        if (_showOnboarding)
          MochiThemeOnboardingOverlay(
            initialThemeId: _activeThemeId,
            onFullyOpaqueChanged: (opaque) {
              if (_onboardingOpaque != opaque && mounted) {
                setState(() => _onboardingOpaque = opaque);
              }
            },
            onPreviewThemeChanged: (previewId) {
              setState(() => _activeThemeId = previewId);
            },
            onFinish: (selected) {
              setState(() {
                _activeThemeId = selected;
                _showOnboarding = false;
                _onboardingOpaque = false;
              });
              GhnDemoPrefs.save(seenOnboarding: true, themeId: selected);
              TopGlassToast.show(
                context,
                selected == 'aurora' ? '已切换至星夜极光' : '已切换至经典纯黑',
              );
            },
            onSkip: () {
              setState(() {
                _showOnboarding = false;
                _onboardingOpaque = false;
              });
              GhnDemoPrefs.save(seenOnboarding: true, themeId: _activeThemeId);
            },
          ),
      ],
    );
  }

  // ─────────────────── Tab 0: 控件（选择按钮、开关、滑块、微交互） ───────────────────

  Widget _buildControlsTab() {
    final topPad = MediaQuery.paddingOf(context).top;
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final headerH = topPad + 54.0;
    final cardBg = _showOpticalBackdrop
        ? Colors.black.withValues(alpha: 0.46)
        : _cardColor;

    return Stack(
      fit: StackFit.expand,
      children: [
        if (_showOpticalBackdrop)
          const Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(painter: _OpticalBackdropPainter()),
            ),
          ),
        FastTopEdgeBlur(
          edges: [
            EdgeBlur(
              type: EdgeType.topEdge,
              size: headerH + 14,
              sigma: 24,
              tintColor: _showOpticalBackdrop
                  ? Colors.black.withValues(alpha: 0.22)
                  : _bgColor.withValues(alpha: 0.46),
              controlPoints: [
                ControlPoint(position: 0.45, type: ControlPointType.visible),
                ControlPoint(position: 1.0, type: ControlPointType.transparent),
              ],
            ),
            EdgeBlur(
              type: EdgeType.bottomEdge,
              size: bottomPad + 86,
              sigma: 20,
              controlPoints: [
                ControlPoint(position: 0.40, type: ControlPointType.visible),
                ControlPoint(position: 1.0, type: ControlPointType.transparent),
              ],
            ),
          ],
          child: ListView(
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            padding: EdgeInsets.fromLTRB(
              16,
              headerH + 14,
              16,
              bottomPad + 112,
            ),
            children: [
              const _GroupHeader('选择按钮'),
              _InsetGroupCard(
                backgroundColor: cardBg,
                children: [
                  _ControlRow(
                    title: '排序方式',
                    trailing: _FluidSelectPillButton(
                      value: _sortMode,
                      options: const [
                        ('按时间', LucideIcons.clock),
                        ('按热度', LucideIcons.flame),
                        ('按名称', LucideIcons.arrowDownAZ),
                      ],
                      onSelected: (v) => setState(() => _sortMode = v),
                    ),
                  ),
                  _ControlRow(
                    title: '刷新模式',
                    trailing: _FluidSelectPillButton(
                      value: _refreshMode,
                      options: const [
                        ('高帧率', LucideIcons.zap),
                        ('均衡模式', LucideIcons.gauge),
                        ('省电模式', LucideIcons.batteryCharging),
                      ],
                      onSelected: (v) => setState(() => _refreshMode = v),
                    ),
                  ),
                  _ControlRow(
                    title: '图标菜单按钮',
                    showDivider: false,
                    trailing: Ios26FluidPopupButton(
                      buttonSize: 36,
                      menuWidth: 184,
                      icon: const Icon(
                        CupertinoIcons.ellipsis,
                        size: 18,
                        color: Colors.white,
                      ),
                      items: [
                        FluidPopupMenuItem(
                          icon: LucideIcons.copy,
                          label: '复制内容',
                          onTap: () => TopGlassToast.show(context, '已复制'),
                        ),
                        FluidPopupMenuItem(
                          icon: LucideIcons.share2,
                          label: '分享',
                          showDividerBelow: true,
                          onTap: () => TopGlassToast.show(context, '已触发分享'),
                        ),
                        FluidPopupMenuItem(
                          icon: LucideIcons.trash2,
                          label: '清空记录',
                          iconColor: const Color(0xFFFF453A),
                          textColor: const Color(0xFFFF453A),
                          onTap: () => TopGlassToast.show(context, '已清空'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              const _GroupHeader('水珠开关'),
              _InsetGroupCard(
                backgroundColor: cardBg,
                children: [
                  _ControlRow(
                    title: '触感反馈',
                    trailing: KyantLiquidToggle(
                      value: _hapticsEnabled,
                      onChanged: (v) => setState(() => _hapticsEnabled = v),
                    ),
                  ),
                  _ControlRow(
                    title: '彩纹背景',
                    trailing: KyantLiquidToggle(
                      value: _showOpticalBackdrop,
                      activeColor: const Color(0xFF0A84FF),
                      onChanged: (v) =>
                          setState(() => _showOpticalBackdrop = v),
                    ),
                  ),
                  _ControlRow(
                    title: '极光配色',
                    showDivider: false,
                    trailing: KyantLiquidToggle(
                      value: _isAurora,
                      activeColor: const Color(0xFFFF5D8F),
                      onChanged: (v) => _setTheme(v ? 'aurora' : 'default'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              const _GroupHeader('水珠滑块'),
              _InsetGroupCard(
                backgroundColor: cardBg,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                    child: Column(
                      children: [
                        _SliderLabeledRow(
                          icon: CupertinoIcons.volume_up,
                          label: '音量',
                          valueText: '${(_volumeVal * 100).round()}%',
                          accentColor: const Color(0xFF0A84FF),
                          child: KyantLiquidSlider(
                            value: _volumeVal,
                            activeColor: const Color(0xFF0A84FF),
                            onChanged: (v) => setState(() => _volumeVal = v),
                          ),
                        ),
                        Divider(
                          height: 22,
                          thickness: 0.5,
                          color: Colors.white.withValues(alpha: 0.10),
                        ),
                        _SliderLabeledRow(
                          icon: CupertinoIcons.sun_max,
                          label: '亮度',
                          valueText: '${(_brightnessVal * 100).round()}%',
                          accentColor: const Color(0xFFFF9F0A),
                          child: KyantLiquidSlider(
                            value: _brightnessVal,
                            activeColor: const Color(0xFFFF9F0A),
                            onChanged: (v) =>
                                setState(() => _brightnessVal = v),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              const _GroupHeader('微交互'),
              _InsetGroupCard(
                backgroundColor: cardBg,
                children: [
                  _SimpleActionRow(
                    title: '文字模糊切换',
                    trailing: MochiBlurText(
                      _kBlurStatusLabels[_blurStatusIdx],
                      hapticOnChange: _hapticsEnabled,
                      style: TextStyle(
                        color: _accentColor,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onTap: () => setState(() {
                      _blurStatusIdx =
                          (_blurStatusIdx + 1) % _kBlurStatusLabels.length;
                    }),
                  ),
                  _SimpleActionRow(
                    title: '长按果冻放大',
                    trailing: Ios26LiquidPressScale(
                      maxScale: 1.24,
                      child: GestureDetector(
                        onTap: () => TopGlassToast.show(context, '请长按按钮体验放大'),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: _accentColor.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: _accentColor.withValues(alpha: 0.55),
                              width: 0.8,
                            ),
                          ),
                          child: Text(
                            '长按',
                            style: TextStyle(
                              color: _accentColor,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                    child: Column(
                      children: [
                        ThinkingOrbPill(
                          mode: _orbMode,
                          label: switch (_orbMode) {
                            ThinkingOrbMode.thinking => '思考中',
                            ThinkingOrbMode.searching => '检索中',
                            ThinkingOrbMode.solving => '推理中',
                          },
                          autoCycle: false,
                          assistantName: 'GHN UI',
                          webSearchEnabled: true,
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: CupertinoSlidingSegmentedControl<
                              ThinkingOrbMode>(
                            groupValue: _orbMode,
                            backgroundColor:
                                Colors.white.withValues(alpha: 0.08),
                            thumbColor: Colors.white.withValues(alpha: 0.18),
                            children: const {
                              ThinkingOrbMode.thinking: Padding(
                                padding: EdgeInsets.symmetric(vertical: 6),
                                child: Text(
                                  '思考',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              ThinkingOrbMode.searching: Padding(
                                padding: EdgeInsets.symmetric(vertical: 6),
                                child: Text(
                                  '检索',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              ThinkingOrbMode.solving: Padding(
                                padding: EdgeInsets.symmetric(vertical: 6),
                                child: Text(
                                  '推理',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            },
                            onValueChanged: (m) {
                              if (m != null) {
                                if (_hapticsEnabled) MochiFineHaptics.tick();
                                setState(() => _orbMode = m);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        // 顶栏 + 右上角融球菜单按钮
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: headerH,
          child: Padding(
            padding: EdgeInsets.fromLTRB(18, topPad + 6, 16, 4),
            child: Row(
              children: [
                const Text(
                  'GHN UI',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 23,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                  ),
                ),
                const Spacer(),
                Ios26FluidPopupButton(
                  buttonSize: 38,
                  menuWidth: 196,
                  icon: const Icon(Icons.add, size: 22, color: Colors.white),
                  items: [
                    FluidPopupMenuItem(
                      icon: LucideIcons.sparkles,
                      label: '打开启动向导',
                      onTap: _openOnboarding,
                    ),
                    FluidPopupMenuItem(
                      icon: LucideIcons.palette,
                      label: _isAurora ? '切换经典纯黑' : '切换星夜极光',
                      onTap: () => _setTheme(_isAurora ? 'default' : 'aurora'),
                    ),
                    FluidPopupMenuItem(
                      icon: LucideIcons.globe,
                      label: '打开网页抽屉',
                      showDividerBelow: true,
                      onTap: () => MochiBrowserSheet.open(
                        context,
                        url: 'https://flutter.dev',
                        fallbackTitle: '网页浏览',
                      ),
                    ),
                    FluidPopupMenuItem(
                      icon: LucideIcons.messageSquare,
                      label: '演示弹窗',
                      onTap: _openDemoDialog,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ─────────────────── Tab 1: 玻璃（单水珠折射、双水滴融球、悬浮玻璃条） ───────────────────

  Widget _buildGlassTab() {
    final topPad = MediaQuery.paddingOf(context).top;
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final headerH = topPad + 54.0;

    return Stack(
      fit: StackFit.expand,
      children: [
        FastTopEdgeBlur(
          edges: [
            EdgeBlur(
              type: EdgeType.topEdge,
              size: headerH + 14,
              sigma: 24,
              tintColor: _bgColor.withValues(alpha: 0.46),
              controlPoints: [
                ControlPoint(position: 0.45, type: ControlPointType.visible),
                ControlPoint(position: 1.0, type: ControlPointType.transparent),
              ],
            ),
            EdgeBlur(
              type: EdgeType.bottomEdge,
              size: bottomPad + 86,
              sigma: 20,
              controlPoints: [
                ControlPoint(position: 0.40, type: ControlPointType.visible),
                ControlPoint(position: 1.0, type: ControlPointType.transparent),
              ],
            ),
          ],
          child: ListView(
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            padding: EdgeInsets.fromLTRB(
              16,
              headerH + 14,
              16,
              bottomPad + 112,
            ),
            children: [
              const _GroupHeader('单水珠折射'),
              _DraggableLiquidLensStage(thickness: _glassThickness),
              const SizedBox(height: 18),

              const _GroupHeader('双水滴融球'),
              _MetaballTwoBlobSandbox(thickness: _glassThickness),
              const SizedBox(height: 18),

              const _GroupHeader('悬浮玻璃胶囊'),
              ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: SizedBox(
                  height: 158,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      const CustomPaint(painter: _OpticalBackdropPainter()),
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          // 单通道 3D 球面折射工具条（音乐播放控制示例）
                          MochiRefractiveBarSurface(
                            height: 50,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            shadowAlpha: 0.24,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _MiniGlassIconBtn(
                                  icon: CupertinoIcons.backward_fill,
                                  onTap: () =>
                                      TopGlassToast.show(context, '上一曲'),
                                ),
                                const SizedBox(width: 8),
                                _MiniGlassIconBtn(
                                  icon: _isPlaying
                                      ? CupertinoIcons.pause_fill
                                      : CupertinoIcons.play_fill,
                                  size: 22,
                                  onTap: () =>
                                      setState(() => _isPlaying = !_isPlaying),
                                ),
                                const SizedBox(width: 8),
                                _MiniGlassIconBtn(
                                  icon: CupertinoIcons.forward_fill,
                                  onTap: () =>
                                      TopGlassToast.show(context, '下一曲'),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          // 7 波段光谱色散胶囊（KyantLiquidPill）
                          KyantLiquidPill(
                            tintColor: Colors.black.withValues(alpha: 0.16),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 5,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  for (final (i, label) in const [
                                    (0, '探索'),
                                    (1, '推荐'),
                                    (2, '收藏'),
                                  ])
                                    GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () {
                                        MochiFineHaptics.tick();
                                        setState(() => _pillTab = i);
                                      },
                                      child: AnimatedContainer(
                                        duration:
                                            const Duration(milliseconds: 200),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _pillTab == i
                                              ? Colors.white
                                                  .withValues(alpha: 0.22)
                                              : Colors.transparent,
                                          borderRadius:
                                              BorderRadius.circular(16),
                                        ),
                                        child: Text(
                                          label,
                                          style: TextStyle(
                                            color: _pillTab == i
                                                ? Colors.white
                                                : Colors.white
                                                    .withValues(alpha: 0.72),
                                            fontSize: 13,
                                            fontWeight: _pillTab == i
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),

              const _GroupHeader('折射参数'),
              _InsetGroupCard(
                backgroundColor: _cardColor,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                    child: _SliderLabeledRow(
                      icon: CupertinoIcons.drop,
                      label: '玻璃厚度',
                      valueText: '${_glassThickness.round()}',
                      accentColor: _accentColor,
                      child: KyantLiquidSlider(
                        value: _glassThickness,
                        min: 12.0,
                        max: 48.0,
                        activeColor: _accentColor,
                        onChanged: (v) => setState(() => _glassThickness = v),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: headerH,
          child: Padding(
            padding: EdgeInsets.fromLTRB(18, topPad + 8, 18, 4),
            child: const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '流体玻璃',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ─────────────────── Tab 2: 浮层（网页抽屉、弹窗、提示条） ───────────────────

  Widget _buildOverlaysTab() {
    final topPad = MediaQuery.paddingOf(context).top;
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final headerH = topPad + 54.0;

    return Stack(
      fit: StackFit.expand,
      children: [
        FastTopEdgeBlur(
          edges: [
            EdgeBlur(
              type: EdgeType.topEdge,
              size: headerH + 14,
              sigma: 24,
              tintColor: _bgColor.withValues(alpha: 0.46),
              controlPoints: [
                ControlPoint(position: 0.45, type: ControlPointType.visible),
                ControlPoint(position: 1.0, type: ControlPointType.transparent),
              ],
            ),
            EdgeBlur(
              type: EdgeType.bottomEdge,
              size: bottomPad + 86,
              sigma: 20,
              controlPoints: [
                ControlPoint(position: 0.40, type: ControlPointType.visible),
                ControlPoint(position: 1.0, type: ControlPointType.transparent),
              ],
            ),
          ],
          child: ListView(
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            padding: EdgeInsets.fromLTRB(
              16,
              headerH + 14,
              16,
              bottomPad + 112,
            ),
            children: [
              const _GroupHeader('网页抽屉'),
              _InsetGroupCard(
                backgroundColor: _cardColor,
                children: [
                  _SimpleActionRow(
                    title: '浅色网页示例',
                    onTap: () => MochiBrowserSheet.open(
                      context,
                      url: 'https://flutter.dev',
                      fallbackTitle: '浅色网页',
                    ),
                  ),
                  _SimpleActionRow(
                    title: '项目开源主页',
                    onTap: () => MochiBrowserSheet.open(
                      context,
                      url: 'https://github.com/drgtdrgtgsd/ghn-ui',
                      fallbackTitle: 'GHN UI',
                    ),
                  ),
                  _SimpleActionRow(
                    title: '文档网页示例',
                    showDivider: false,
                    onTap: () => MochiBrowserSheet.open(
                      context,
                      url: 'https://dart.dev',
                      fallbackTitle: '文档示例',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              const _GroupHeader('弹窗与提示'),
              _InsetGroupCard(
                backgroundColor: _cardColor,
                children: [
                  _SimpleActionRow(
                    title: '确认弹窗',
                    onTap: _openDemoDialog,
                  ),
                  _SimpleActionRow(
                    title: '警示弹窗',
                    onTap: () async {
                      final confirmed = await showIos26ConfirmDialog(
                        context: context,
                        title: '重置本地演示偏好？',
                        message: '仅重置本演示的引导记录与主题偏好。',
                        cancelText: '取消',
                        confirmText: '重置',
                        isDestructive: true,
                      );
                      if (confirmed && mounted) {
                        await GhnDemoPrefs.save(
                          seenOnboarding: false,
                          themeId: 'default',
                        );
                        if (mounted) {
                          TopGlassToast.show(context, '已重置，下次启动进入向导');
                        }
                      }
                    },
                  ),
                  _SimpleActionRow(
                    title: '顶部提示条',
                    showDivider: false,
                    onTap: () => TopGlassToast.show(context, '顶部毛玻璃提示已触发'),
                  ),
                ],
              ),
            ],
          ),
        ),

        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: headerH,
          child: Padding(
            padding: EdgeInsets.fromLTRB(18, topPad + 8, 18, 4),
            child: const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '浮层交互',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ─────────────────── Tab 3: 外观（主题与向导） ───────────────────

  Widget _buildAppearanceTab() {
    final topPad = MediaQuery.paddingOf(context).top;
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final headerH = topPad + 54.0;

    return Stack(
      fit: StackFit.expand,
      children: [
        FastTopEdgeBlur(
          edges: [
            EdgeBlur(
              type: EdgeType.topEdge,
              size: headerH + 14,
              sigma: 24,
              tintColor: _bgColor.withValues(alpha: 0.46),
              controlPoints: [
                ControlPoint(position: 0.45, type: ControlPointType.visible),
                ControlPoint(position: 1.0, type: ControlPointType.transparent),
              ],
            ),
            EdgeBlur(
              type: EdgeType.bottomEdge,
              size: bottomPad + 86,
              sigma: 20,
              controlPoints: [
                ControlPoint(position: 0.40, type: ControlPointType.visible),
                ControlPoint(position: 1.0, type: ControlPointType.transparent),
              ],
            ),
          ],
          child: ListView(
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            padding: EdgeInsets.fromLTRB(
              16,
              headerH + 14,
              16,
              bottomPad + 112,
            ),
            children: [
              const _GroupHeader('主题风格'),
              MochiDualThemeCards(
                selectedThemeId: _activeThemeId,
                onSelect: (id) => _setTheme(id),
              ),
              const SizedBox(height: 20),

              const _GroupHeader('启动向导'),
              _InsetGroupCard(
                backgroundColor: _cardColor,
                children: [
                  _SimpleActionRow(
                    title: '重新打开向导',
                    onTap: _openOnboarding,
                  ),
                  _SimpleActionRow(
                    title: '重置首次启动',
                    showDivider: false,
                    onTap: () async {
                      await GhnDemoPrefs.save(
                        seenOnboarding: false,
                        themeId: _activeThemeId,
                      );
                      if (mounted) {
                        TopGlassToast.show(context, '下次打开将自动进入向导');
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 20),

              const _GroupHeader('关于'),
              _InsetGroupCard(
                backgroundColor: _cardColor,
                children: const [
                  _KeyValueRow(label: '名称', value: 'GHN UI'),
                  _KeyValueRow(label: '版本', value: '2.0.0'),
                  _KeyValueRow(
                    label: '许可协议',
                    value: 'MITNC-1.0',
                    showDivider: false,
                  ),
                ],
              ),
            ],
          ),
        ),

        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: headerH,
          child: Padding(
            padding: EdgeInsets.fromLTRB(18, topPad + 8, 18, 4),
            child: const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '外观',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _openDemoDialog() async {
    final bool ok = await showIos26ConfirmDialog(
      context: context,
      title: '流体玻璃弹窗',
      message: '点击后从指尖原位弹射展开，支持拖动形变与选项划选震动。',
      cancelText: '关闭',
      confirmText: '确定',
    );
    if (ok && mounted) {
      TopGlassToast.show(context, '已确认');
    }
  }
}

// ─────────────────── 点击原地融球展开成选项的流体选择按钮 ───────────────────

class _FluidSelectPillButton extends StatelessWidget {
  const _FluidSelectPillButton({
    required this.value,
    required this.options,
    required this.onSelected,
  });

  final String value;
  final List<(String, IconData)> options;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return Ios26FluidPopupButton(
      buttonSize: 34,
      buttonPadding: const EdgeInsets.symmetric(horizontal: 12),
      menuWidth: 184,
      restingShadowAlpha: 0.14,
      icon: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          MochiBlurText(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 4),
          Icon(
            CupertinoIcons.chevron_up_chevron_down,
            size: 13,
            color: Colors.white.withValues(alpha: 0.72),
          ),
        ],
      ),
      items: [
        for (final (label, icon) in options)
          FluidPopupMenuItem(
            icon: icon,
            label: label,
            checked: label == value,
            onTap: () => onSelected(label),
          ),
      ],
    );
  }
}

class _MiniGlassIconBtn extends StatelessWidget {
  const _MiniGlassIconBtn({
    required this.icon,
    required this.onTap,
    this.size = 18,
  });

  final IconData icon;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        MochiFineHaptics.tick();
        onTap();
      },
      child: SizedBox(
        width: 40,
        height: 40,
        child: Center(
          child: Icon(icon, size: size, color: Colors.white),
        ),
      ),
    );
  }
}

// ─────────────────── 可自由拖拽的单水珠光学折射体验台 ───────────────────

class _DraggableLiquidLensStage extends StatefulWidget {
  const _DraggableLiquidLensStage({required this.thickness});

  final double thickness;

  @override
  State<_DraggableLiquidLensStage> createState() =>
      _DraggableLiquidLensStageState();
}

class _DraggableLiquidLensStageState extends State<_DraggableLiquidLensStage>
    with SingleTickerProviderStateMixin {
  Offset _offset = Offset.zero;
  bool _dragging = false;
  late final AnimationController _springCtrl;
  Offset _animFrom = Offset.zero;

  @override
  void initState() {
    super.initState();
    _springCtrl = AnimationController.unbounded(vsync: this)
      ..addListener(() {
        final t = _springCtrl.value;
        setState(() {
          _offset = Offset(_animFrom.dx * (1.0 - t), _animFrom.dy * (1.0 - t));
        });
      });
  }

  @override
  void dispose() {
    _springCtrl.dispose();
    super.dispose();
  }

  void _snapBack() {
    _dragging = false;
    _animFrom = _offset;
    _springCtrl.animateWith(
      SpringSimulation(
        const SpringDescription(mass: 1.0, stiffness: 260.0, damping: 18.0),
        0.0,
        1.0,
        0.0,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: SizedBox(
        height: 172,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final w = constraints.maxWidth;
            const h = 172.0;
            const pillW = 136.0;
            const pillH = 54.0;
            final maxDx = (w - pillW) * 0.5 - 12.0;
            const maxDy = (h - pillH) * 0.5 - 12.0;
            final center = Offset(w * 0.5 + _offset.dx, h * 0.5 + _offset.dy);
            final platterRect = Rect.fromCenter(
              center: center,
              width: pillW,
              height: pillH,
            );

            return RawGestureDetector(
              behavior: HitTestBehavior.opaque,
              gestures: <Type, GestureRecognizerFactory>{
                _EagerPanGestureRecognizer:
                    GestureRecognizerFactoryWithHandlers<
                        _EagerPanGestureRecognizer>(
                  () => _EagerPanGestureRecognizer(debugOwner: this),
                  (_EagerPanGestureRecognizer instance) {
                    instance.onStart = (_) {
                      _springCtrl.stop();
                      setState(() => _dragging = true);
                      MochiFineHaptics.tick();
                    };
                    instance.onUpdate = (d) {
                      setState(() {
                        _offset = Offset(
                          (_offset.dx + d.delta.dx).clamp(-maxDx, maxDx),
                          (_offset.dy + d.delta.dy).clamp(-maxDy, maxDy),
                        );
                      });
                    };
                    instance.onEnd = (_) => _snapBack();
                    instance.onCancel = _snapBack;
                  },
                ),
              },
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const CustomPaint(painter: _OpticalBackdropPainter()),
                  Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '流体玻璃',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.90),
                            fontSize: 28,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 3.0,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '实时光学折射与色散',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.72),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  MochiMetaballGlassSurface.signatureLiquid(
                    platterRect: platterRect,
                    platterRadius: pillH * 0.5,
                    thickness: widget.thickness,
                    refractiveIndex: 1.62,
                    blurSigmaDp: 2.2,
                    chromaticAberration: 0.42,
                    glassColor: Colors.white.withValues(alpha: 0.08),
                    touchLocal: _dragging ? center : null,
                    glowStrength: _dragging ? 0.55 : 0.0,
                    shadowAlpha: 0.24,
                    child: const SizedBox.expand(),
                  ),
                  Positioned.fromRect(
                    rect: platterRect,
                    child: IgnorePointer(
                      child: Center(
                        child: Text(
                          _dragging ? '松手回弹' : '拖动水珠',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.94),
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            shadows: const [
                              Shadow(color: Color(0x55000000), blurRadius: 6),
                            ],
                          ),
                        ),
                      ),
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

// ─────────────────── 双水滴融球实时交互沙盒 ───────────────────

class _MetaballTwoBlobSandbox extends StatefulWidget {
  const _MetaballTwoBlobSandbox({required this.thickness});

  final double thickness;

  @override
  State<_MetaballTwoBlobSandbox> createState() =>
      _MetaballTwoBlobSandboxState();
}

class _MetaballTwoBlobSandboxState extends State<_MetaballTwoBlobSandbox> {
  Offset _dragOffset = const Offset(76, 0);
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: SizedBox(
        height: 196,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final w = constraints.maxWidth;
            const h = 196.0;
            final anchorCenter = Offset(w * 0.38, h * 0.5);
            final anchorRect = Rect.fromCenter(
              center: anchorCenter,
              width: 92,
              height: 60,
            );
            final dragCenter = Offset(
              (anchorCenter.dx + _dragOffset.dx).clamp(38.0, w - 38.0),
              (anchorCenter.dy + _dragOffset.dy).clamp(38.0, h - 38.0),
            );
            final dragRect = Rect.fromCenter(
              center: dragCenter,
              width: _dragging ? 72 : 64,
              height: _dragging ? 72 : 64,
            );

            return RawGestureDetector(
              behavior: HitTestBehavior.opaque,
              gestures: <Type, GestureRecognizerFactory>{
                _EagerPanGestureRecognizer:
                    GestureRecognizerFactoryWithHandlers<
                        _EagerPanGestureRecognizer>(
                  () => _EagerPanGestureRecognizer(debugOwner: this),
                  (_EagerPanGestureRecognizer instance) {
                    instance.onStart = (d) {
                      setState(() {
                        _dragging = true;
                        _dragOffset = d.localPosition - anchorCenter;
                      });
                      MochiFineHaptics.tick();
                    };
                    instance.onUpdate = (d) {
                      setState(() {
                        _dragOffset = d.localPosition - anchorCenter;
                      });
                    };
                    instance.onEnd = (_) => setState(() => _dragging = false);
                    instance.onCancel = () => setState(() => _dragging = false);
                  },
                ),
              },
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const CustomPaint(painter: _OpticalBackdropPainter()),
                  Center(
                    child: Text(
                      '水滴融球',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.78),
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 3.0,
                      ),
                    ),
                  ),
                  MochiMetaballGlassSurface.signatureLiquid(
                    platterRect: anchorRect,
                    platterRadius: 30,
                    partnerRect: dragRect,
                    partnerRadius: dragRect.width * 0.5,
                    blendDp: 34.0,
                    thickness: widget.thickness,
                    refractiveIndex: 1.62,
                    blurSigmaDp: 2.0,
                    chromaticAberration: 0.45,
                    glassColor: Colors.white.withValues(alpha: 0.08),
                    touchLocal: _dragging ? dragCenter : null,
                    glowStrength: _dragging ? 0.55 : 0.0,
                    shadowAlpha: 0.22,
                    child: const SizedBox.expand(),
                  ),
                  Positioned.fromRect(
                    rect: dragRect,
                    child: IgnorePointer(
                      child: Center(
                        child: Icon(
                          CupertinoIcons.move,
                          size: 19,
                          color: Colors.white.withValues(alpha: 0.90),
                        ),
                      ),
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

class _EagerPanGestureRecognizer extends PanGestureRecognizer {
  _EagerPanGestureRecognizer({super.debugOwner});

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}

class _OpticalBackdropPainter extends CustomPainter {
  const _OpticalBackdropPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final Rect full = Offset.zero & size;
    canvas.drawRect(
      full,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF0F172A),
            Color(0xFF1E3A8A),
            Color(0xFF7C3AED),
            Color(0xFFDB2777),
            Color(0xFFF59E0B),
          ],
          stops: [0.0, 0.26, 0.54, 0.80, 1.0],
        ).createShader(full),
    );

    final Paint stripePaint = Paint()..color = const Color(0x22FFFFFF);
    const double step = 28.0;
    for (double x = -size.height; x < size.width + size.height; x += step) {
      canvas.drawLine(
        Offset(x, 0),
        Offset(x + size.height * 0.55, size.height),
        stripePaint..strokeWidth = 6.0,
      );
    }

    final Paint gridPaint = Paint()
      ..color = const Color(0x1EFFFFFF)
      ..strokeWidth = 0.8;
    for (double y = 20; y < size.height; y += 22) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _OpticalBackdropPainter oldDelegate) => false;
}

// ─────────────────── 标准原生分组列表积木 ───────────────────

class _GroupHeader extends StatelessWidget {
  const _GroupHeader(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      child: Text(
        text,
        style: TextStyle(
          color: Colors.white.withValues(alpha: 0.50),
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _InsetGroupCard extends StatelessWidget {
  const _InsetGroupCard({
    required this.backgroundColor,
    required this.children,
  });

  final Color backgroundColor;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.08),
          width: 0.5,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: children,
      ),
    );
  }
}

class _ControlRow extends StatelessWidget {
  const _ControlRow({
    required this.title,
    required this.trailing,
    this.showDivider = true,
  });

  final String title;
  final Widget trailing;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 14, 12),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              trailing,
            ],
          ),
        ),
        if (showDivider)
          Divider(
            height: 0.5,
            thickness: 0.5,
            indent: 16,
            color: Colors.white.withValues(alpha: 0.09),
          ),
      ],
    );
  }
}

class _SliderLabeledRow extends StatelessWidget {
  const _SliderLabeledRow({
    required this.icon,
    required this.label,
    required this.valueText,
    required this.accentColor,
    required this.child,
  });

  final IconData icon;
  final String label;
  final String valueText;
  final Color accentColor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            Icon(icon, size: 17, color: Colors.white.withValues(alpha: 0.72)),
            const SizedBox(width: 8),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
            ),
            const Spacer(),
            Text(
              valueText,
              style: TextStyle(
                color: accentColor,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        child,
      ],
    );
  }
}

class _SimpleActionRow extends StatelessWidget {
  const _SimpleActionRow({
    required this.title,
    this.onTap,
    this.trailing,
    this.showDivider = true,
  });

  final String title;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final row = Padding(
      padding: const EdgeInsets.fromLTRB(16, 13, 14, 13),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          if (trailing != null)
            trailing!
          else
            Icon(
              CupertinoIcons.chevron_right,
              size: 16,
              color: Colors.white.withValues(alpha: 0.28),
            ),
        ],
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (onTap != null)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              MochiFineHaptics.tick();
              onTap!();
            },
            child: row,
          )
        else
          row,
        if (showDivider)
          Divider(
            height: 0.5,
            thickness: 0.5,
            indent: 16,
            color: Colors.white.withValues(alpha: 0.09),
          ),
      ],
    );
  }
}

class _KeyValueRow extends StatelessWidget {
  const _KeyValueRow({
    required this.label,
    required this.value,
    this.showDivider = true,
  });

  final String label;
  final String value;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
          child: Row(
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const Spacer(),
              Text(
                value,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.48),
                  fontSize: 14.5,
                ),
              ),
            ],
          ),
        ),
        if (showDivider)
          Divider(
            height: 0.5,
            thickness: 0.5,
            indent: 16,
            color: Colors.white.withValues(alpha: 0.09),
          ),
      ],
    );
  }
}
