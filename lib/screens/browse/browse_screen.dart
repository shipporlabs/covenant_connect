import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../config/app_config.dart';
import '../../models/profile.dart';
import '../../repositories/spotlight_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_card.dart';
import '../../widgets/member_avatar.dart';
import '../../widgets/screen_header.dart';

/// "Browse everyone", backed by the **confirmed**
/// `GET /api/public/mobile/members` endpoint (v3 mobile API guide) —
/// paginated, server-filtered, with hidden/blocked members already
/// removed and staff shown with an "Admin" badge.
///
/// The filter row was reworked to match the design: a scrollable strip
/// of one-tap quick filters (All / Verified / a popular location / a
/// popular timeline) plus a "Filters" chip that opens the full sheet
/// (gender, goal, denomination, faith level, age range, and free-text
/// location/timeline) for anything the quick chips don't cover. Every
/// field maps straight onto a `fetchMembers(...)` query param the
/// backend already accepts — nothing here is invented client-side
/// filtering; a chip just sets state that gets sent to the server, and
/// the server's own `allowed_filters`/`ignored_filters` response decides
/// what actually takes effect. A chip whose field comes back in
/// `ignored_filters` shows a lock icon and explains the upgrade instead
/// of silently doing nothing.
class BrowseScreen extends StatefulWidget {
  const BrowseScreen({super.key});

  @override
  State<BrowseScreen> createState() => _BrowseScreenState();
}

/// One quick-filter chip: a field + a specific value it sets when tapped
/// (tapping again clears it). The location/timeline values here are
/// popular presets to match the design, not the only values the field
/// accepts — the "Filters" sheet lets a member type any value.
class _QuickFilter {
  const _QuickFilter(this.label, this.field, this.value);
  final String label;
  final String field;
  final String value;
}

const _quickLocationFilters = [_QuickFilter('Lagos', 'location', 'Lagos')];
const _quickTimelineFilters = [_QuickFilter('Within a year', 'timeline', 'Within a year')];

class _BrowseScreenState extends State<BrowseScreen> {
  final _repository = SpotlightRepository();
  String _query = '';

  // Filter state — every field here is a direct `fetchMembers(...)` param.
  bool _verifiedOnly = false;
  String? _location;
  String? _timeline;
  String? _gender;
  String? _goal;
  String? _denomination;
  String? _faithLevel;
  int? _ageMin;
  int? _ageMax;

  List<Profile> _members = [];
  List<String> _ignoredFilters = const [];
  int _total = 0;
  int _page = 1;
  bool _loading = true;
  bool _loadingMore = false;

  static const _pageSize = 20;

  @override
  void initState() {
    super.initState();
    _load();
  }

  bool get _hasAnyFilter =>
      _verifiedOnly ||
      _location != null ||
      _timeline != null ||
      _gender != null ||
      _goal != null ||
      _denomination != null ||
      _faithLevel != null ||
      _ageMin != null ||
      _ageMax != null;

  bool _isLocked(String field) => _ignoredFilters.contains(field);

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final result = await _repository.fetchMembers(
        page: 1,
        pageSize: _pageSize,
        search: _query.isEmpty ? null : _query,
        verified: _verifiedOnly ? true : null,
        location: _location,
        timeline: _timeline,
        gender: _gender,
        goal: _goal,
        denomination: _denomination,
        faithLevel: _faithLevel,
        ageMin: _ageMin,
        ageMax: _ageMax,
      );
      if (mounted) {
        setState(() {
          _members = result.members;
          _ignoredFilters = result.ignoredFilters;
          _total = result.total;
          _page = 1;
        });
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _members.length >= _total) return;
    setState(() => _loadingMore = true);
    try {
      final nextPage = _page + 1;
      final result = await _repository.fetchMembers(
        page: nextPage,
        pageSize: _pageSize,
        search: _query.isEmpty ? null : _query,
        verified: _verifiedOnly ? true : null,
        location: _location,
        timeline: _timeline,
        gender: _gender,
        goal: _goal,
        denomination: _denomination,
        faithLevel: _faithLevel,
        ageMin: _ageMin,
        ageMax: _ageMax,
      );
      if (mounted) {
        setState(() {
          _members = [..._members, ...result.members];
          _page = nextPage;
        });
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _showLockedNotice(String label) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Upgrade your plan to filter by $label.')),
    );
  }

  void _clearAll() {
    setState(() {
      _verifiedOnly = false;
      _location = null;
      _timeline = null;
      _gender = null;
      _goal = null;
      _denomination = null;
      _faithLevel = null;
      _ageMin = null;
      _ageMax = null;
    });
    _load();
  }

  void _toggleVerified() {
    if (_isLocked('verified')) return _showLockedNotice('Verified');
    setState(() => _verifiedOnly = !_verifiedOnly);
    _load();
  }

  void _toggleQuick(_QuickFilter filter, String? current, ValueChanged<String?> apply) {
    if (_isLocked(filter.field)) return _showLockedNotice(filter.label);
    apply(current == filter.value ? null : filter.value);
    _load();
  }

  Future<void> _openMoreFilters() async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: AppColors.ink,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppDimens.radiusCard * 2)),
      ),
      builder: (sheetContext) => _MoreFiltersSheet(
        location: _location,
        timeline: _timeline,
        gender: _gender,
        goal: _goal,
        denomination: _denomination,
        faithLevel: _faithLevel,
        ageMin: _ageMin,
        ageMax: _ageMax,
        ignoredFilters: _ignoredFilters,
        onApply: (location, timeline, gender, goal, denomination, faithLevel, ageMin, ageMax) {
          setState(() {
            _location = location;
            _timeline = timeline;
            _gender = gender;
            _goal = goal;
            _denomination = denomination;
            _faithLevel = faithLevel;
            _ageMin = ageMin;
            _ageMax = ageMax;
          });
        },
      ),
    );
    if (result == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: AppDimens.space3),
              Row(
                children: [
                  // Browse now opens from the Matches tab (v3.4), so it
                  // needs a way back.
                  if (context.canPop())
                    IconButton(
                      onPressed: () => context.pop(),
                      icon: const Icon(Icons.chevron_left, color: AppColors.cream),
                    ),
                  Expanded(
                    child: ScreenHeader(
                      title: 'Browse members',
                      subtitle: _loading ? 'Loading...' : '$_total member${_total == 1 ? '' : 's'}',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppDimens.space4),
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: AppDimens.space3),
                      decoration: BoxDecoration(
                        color: AppColors.cardFillDark,
                        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                        border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.search, size: 18, color: AppColors.muted),
                          const SizedBox(width: AppDimens.space2),
                          Expanded(
                            child: TextField(
                              style: AppTextStyles.body(),
                              onChanged: (v) => _query = v,
                              onSubmitted: (_) => _load(),
                              decoration: InputDecoration(
                                hintText: 'Search name, city, church',
                                hintStyle: AppTextStyles.secondary(),
                                border: InputBorder.none,
                                isDense: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: AppDimens.space3),
                  InkWell(
                    onTap: () => _load(),
                    child: Container(
                      width: AppDimens.minTapTarget,
                      height: AppDimens.minTapTarget,
                      decoration: BoxDecoration(
                        color: AppColors.cardFillActive,
                        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                        border: Border.all(color: AppColors.lime, width: AppDimens.borderWidth),
                      ),
                      child: const Icon(Icons.refresh, size: 18, color: AppColors.lime),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppDimens.space3),
              _buildFilterBar(),
              const SizedBox(height: AppDimens.space4),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator(color: AppColors.lime))
                    : _members.isEmpty
                        ? Center(
                            child: Text(
                              'No members match yet — try a different search.',
                              style: AppTextStyles.secondary(),
                              textAlign: TextAlign.center,
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: () => _load(),
                            color: AppColors.lime,
                            child: NotificationListener<ScrollNotification>(
                              onNotification: (notification) {
                                if (notification.metrics.pixels >= notification.metrics.maxScrollExtent - 200) {
                                  _loadMore();
                                }
                                return false;
                              },
                              child: GridView.builder(
                                padding: const EdgeInsets.only(bottom: AppDimens.space4),
                                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 2,
                                  mainAxisSpacing: AppDimens.space3,
                                  crossAxisSpacing: AppDimens.space3,
                                  childAspectRatio: 0.78,
                                ),
                                itemCount: _members.length,
                                itemBuilder: (context, i) => _MemberCard(
                                  profile: _members[i],
                                  onSave: () async {
                                    try {
                                      await _repository.saveMatch(_members[i].id);
                                      if (mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(const SnackBar(content: Text('Saved.')));
                                      }
                                    } catch (error) {
                                      if (mounted) BackendError.showSnackBar(context, error);
                                    }
                                  },
                                ),
                              ),
                            ),
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFilterBar() {
    return SizedBox(
      height: 34,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          _chip(label: 'All', active: !_hasAnyFilter, onTap: _hasAnyFilter ? _clearAll : null),
          const SizedBox(width: AppDimens.space2),
          _chip(
            label: 'Verified',
            active: _verifiedOnly,
            locked: _isLocked('verified'),
            onTap: _toggleVerified,
          ),
          for (final quick in _quickLocationFilters) ...[
            const SizedBox(width: AppDimens.space2),
            _chip(
              label: quick.label,
              active: _location == quick.value,
              locked: _isLocked('location'),
              onTap: () => _toggleQuick(quick, _location, (v) => _location = v),
            ),
          ],
          for (final quick in _quickTimelineFilters) ...[
            const SizedBox(width: AppDimens.space2),
            _chip(
              label: quick.label,
              active: _timeline == quick.value,
              locked: _isLocked('timeline'),
              onTap: () => _toggleQuick(quick, _timeline, (v) => _timeline = v),
            ),
          ],
          const SizedBox(width: AppDimens.space2),
          _chip(
            label: 'Filters',
            icon: Icons.tune,
            active: _gender != null ||
                _goal != null ||
                _denomination != null ||
                _faithLevel != null ||
                _ageMin != null ||
                _ageMax != null,
            onTap: _openMoreFilters,
          ),
        ],
      ),
    );
  }

  Widget _chip({
    required String label,
    required bool active,
    bool locked = false,
    IconData? icon,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: locked ? () => _showLockedNotice(label) : onTap,
      child: Opacity(
        opacity: locked ? 0.5 : 1,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: AppDimens.space3, vertical: AppDimens.space2),
          decoration: BoxDecoration(
            color: active ? AppColors.lime : AppColors.cardFillDark,
            borderRadius: BorderRadius.circular(AppDimens.radiusPill),
            border: active ? null : Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (locked) ...[
                Icon(Icons.lock_outline, size: 11, color: active ? AppColors.ink : AppColors.muted),
                const SizedBox(width: 4),
              ] else if (icon != null) ...[
                Icon(icon, size: 12, color: active ? AppColors.ink : AppColors.cream),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: TextStyle(
                  fontFamily: 'Outfit',
                  fontWeight: FontWeight.w700,
                  fontSize: 9.5,
                  color: active ? AppColors.ink : AppColors.cream,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The full filter sheet — free-text location/timeline plus gender,
/// goal, denomination, faith level and an age range. Every field mirrors
/// a `fetchMembers(...)` param; a field whose name is in [ignoredFilters]
/// is shown locked and disabled rather than silently accepted and then
/// dropped by the server.
class _MoreFiltersSheet extends StatefulWidget {
  const _MoreFiltersSheet({
    required this.location,
    required this.timeline,
    required this.gender,
    required this.goal,
    required this.denomination,
    required this.faithLevel,
    required this.ageMin,
    required this.ageMax,
    required this.ignoredFilters,
    required this.onApply,
  });

  final String? location;
  final String? timeline;
  final String? gender;
  final String? goal;
  final String? denomination;
  final String? faithLevel;
  final int? ageMin;
  final int? ageMax;
  final List<String> ignoredFilters;
  final void Function(
    String? location,
    String? timeline,
    String? gender,
    String? goal,
    String? denomination,
    String? faithLevel,
    int? ageMin,
    int? ageMax,
  ) onApply;

  @override
  State<_MoreFiltersSheet> createState() => _MoreFiltersSheetState();
}

class _MoreFiltersSheetState extends State<_MoreFiltersSheet> {
  late final _locationController = TextEditingController(text: widget.location ?? '');
  late final _denominationController = TextEditingController(text: widget.denomination ?? '');
  late final _ageMinController = TextEditingController(text: widget.ageMin?.toString() ?? '');
  late final _ageMaxController = TextEditingController(text: widget.ageMax?.toString() ?? '');

  late String? _timeline = widget.timeline;
  late String? _gender = widget.gender;
  late String? _faithLevel = widget.faithLevel;

  static const _timelineOptions = ['Within 6 months', 'Within a year', '1-2 years', 'No rush'];
  static const _genderOptions = ['Male', 'Female'];
  static const _faithLevelOptions = ['Growing', 'Committed', 'Deeply rooted'];

  bool _locked(String field) {
    if (field == 'age') {
      // The guide's query params are `age_min`/`age_max` separately, but
      // doesn't confirm which name(s) `ignored_filters` echoes back for
      // the age range — check both alongside a bare "age" to be safe.
      return widget.ignoredFilters.contains('age_min') ||
          widget.ignoredFilters.contains('age_max') ||
          widget.ignoredFilters.contains('age');
    }
    return widget.ignoredFilters.contains(field);
  }

  @override
  void dispose() {
    _locationController.dispose();
    _denominationController.dispose();
    _ageMinController.dispose();
    _ageMaxController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: AppDimens.pageMargin,
        right: AppDimens.pageMargin,
        top: AppDimens.space4,
        bottom: MediaQuery.of(context).viewInsets.bottom + AppDimens.space4,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Filters', style: AppTextStyles.displaySmall()),
                GestureDetector(
                  onTap: () {
                    setState(() {
                      _locationController.clear();
                      _denominationController.clear();
                      _ageMinController.clear();
                      _ageMaxController.clear();
                      _timeline = null;
                      _gender = null;
                      _faithLevel = null;
                    });
                  },
                  child: Text('Clear', style: AppTextStyles.bodyBold(color: AppColors.lime)),
                ),
              ],
            ),
            const SizedBox(height: AppDimens.space4),
            _label('Location', locked: _locked('location')),
            const SizedBox(height: AppDimens.space2),
            _textField(_locationController, 'e.g. Lagos', enabled: !_locked('location')),
            const SizedBox(height: AppDimens.space4),
            _label('Timeline', locked: _locked('timeline')),
            const SizedBox(height: AppDimens.space2),
            _optionWrap(_timelineOptions, _timeline, _locked('timeline'), (v) => setState(() => _timeline = v)),
            const SizedBox(height: AppDimens.space4),
            _label('Gender', locked: _locked('gender')),
            const SizedBox(height: AppDimens.space2),
            _optionWrap(_genderOptions, _gender, _locked('gender'), (v) => setState(() => _gender = v)),
            const SizedBox(height: AppDimens.space4),
            _label('Faith level', locked: _locked('faith_level')),
            const SizedBox(height: AppDimens.space2),
            _optionWrap(
                _faithLevelOptions, _faithLevel, _locked('faith_level'), (v) => setState(() => _faithLevel = v)),
            const SizedBox(height: AppDimens.space4),
            _label('Denomination', locked: _locked('denomination')),
            const SizedBox(height: AppDimens.space2),
            _textField(_denominationController, 'e.g. Baptist', enabled: !_locked('denomination')),
            const SizedBox(height: AppDimens.space4),
            _label('Age range', locked: _locked('age')),
            const SizedBox(height: AppDimens.space2),
            Row(
              children: [
                Expanded(
                    child: _textField(_ageMinController, 'Min', enabled: !_locked('age'), numeric: true)),
                const SizedBox(width: AppDimens.space3),
                Expanded(
                    child: _textField(_ageMaxController, 'Max', enabled: !_locked('age'), numeric: true)),
              ],
            ),
            const SizedBox(height: AppDimens.space6),
            SizedBox(
              width: double.infinity,
              height: AppDimens.buttonHeight,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.lime,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppDimens.radiusCard)),
                ),
                onPressed: () {
                  widget.onApply(
                    _locationController.text.trim().isEmpty ? null : _locationController.text.trim(),
                    _timeline,
                    _gender,
                    null, // goal isn't exposed in this sheet's UI yet — no design reference for its options.
                    _denominationController.text.trim().isEmpty ? null : _denominationController.text.trim(),
                    _faithLevel,
                    int.tryParse(_ageMinController.text.trim()),
                    int.tryParse(_ageMaxController.text.trim()),
                  );
                  Navigator.of(context).pop(true);
                },
                child: Text('Apply filters', style: AppTextStyles.bodyBold(color: AppColors.ink)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _label(String text, {required bool locked}) {
    return Row(
      children: [
        Text(text, style: AppTextStyles.label(color: AppColors.muted)),
        if (locked) ...[
          const SizedBox(width: 4),
          Icon(Icons.lock_outline, size: 11, color: AppColors.muted),
          const SizedBox(width: 4),
          Text('Needs a higher plan', style: AppTextStyles.secondary()),
        ],
      ],
    );
  }

  Widget _textField(TextEditingController controller, String hint, {required bool enabled, bool numeric = false}) {
    return TextField(
      controller: controller,
      enabled: enabled,
      keyboardType: numeric ? TextInputType.number : TextInputType.text,
      style: AppTextStyles.body(),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: AppTextStyles.secondary(),
        filled: true,
        fillColor: AppColors.cardFillDark,
        contentPadding: const EdgeInsets.symmetric(horizontal: AppDimens.space3, vertical: AppDimens.space3),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppDimens.radiusCard),
          borderSide: BorderSide(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
        ),
      ),
    );
  }

  Widget _optionWrap(List<String> options, String? selected, bool locked, ValueChanged<String?> onSelect) {
    return Opacity(
      opacity: locked ? 0.5 : 1,
      child: Wrap(
        spacing: AppDimens.space2,
        runSpacing: AppDimens.space2,
        children: options.map((option) {
          final isSelected = selected == option;
          return GestureDetector(
            onTap: locked ? null : () => onSelect(isSelected ? null : option),
            child: AppPill(label: option, filled: isSelected),
          );
        }).toList(),
      ),
    );
  }
}

/// One member's card in the browse grid. The name/location/tag block was
/// tightened to match the design — less bottom padding, and the gap
/// between the name row and the "Verified" tag closed up so the text
/// sits close to the photo instead of floating in a tall footer.
class _MemberCard extends StatelessWidget {
  const _MemberCard({required this.profile, required this.onSave});

  final Profile profile;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => context.push('/matches/member/${profile.id}'),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
        child: Container(
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    MemberAvatar(
                      storagePath: profile.photoUrl,
                      bucket: AppConfig.bucketProfilePhotos,
                    ),
                    if (profile.isStaff)
                      Positioned(
                        top: AppDimens.space2,
                        left: AppDimens.space2,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.lime,
                            borderRadius: BorderRadius.circular(AppDimens.radiusPill),
                          ),
                          child: Text('Admin', style: AppTextStyles.label(color: AppColors.ink)),
                        ),
                      ),
                  ],
                ),
              ),
              Container(
                width: double.infinity,
                color: AppColors.ink,
                // Tightened from `space3` on every side to `space2`
                // horizontal / `space1` vertical, matching the design's
                // name block sitting close to the photo instead of
                // floating in a tall footer.
                padding: const EdgeInsets.symmetric(horizontal: AppDimens.space2, vertical: AppDimens.space1),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${profile.name ?? 'Member'}${profile.age != null ? ', ${profile.age}' : ''}',
                            style: AppTextStyles.bodyBold(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        GestureDetector(
                          onTap: onSave,
                          child: const Icon(Icons.favorite_border, size: 16, color: AppColors.lime),
                        ),
                      ],
                    ),
                    Text(
                      [profile.location, profile.maritalStatus].whereType<String>().join(' · '),
                      style: AppTextStyles.secondary(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (profile.isVerified) ...[
                      const SizedBox(height: AppDimens.space1),
                      const AppPill(label: 'Verified', active: true),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
