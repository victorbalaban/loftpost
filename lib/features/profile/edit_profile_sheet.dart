import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../auth/auth_controller.dart';
import '../auth/auth_models.dart';
import 'profile_avatars.dart';

/// Opens a modal sheet to edit the current user's avatar, display name, and bio.
Future<void> showEditProfileSheet(
  BuildContext context, {
  required UserProfile profile,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => EditProfileSheet(profile: profile),
  );
}

class EditProfileSheet extends ConsumerStatefulWidget {
  const EditProfileSheet({super.key, required this.profile});

  final UserProfile profile;

  @override
  ConsumerState<EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends ConsumerState<EditProfileSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _bioCtrl;
  late String _selectedAvatarId;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.profile.displayName ?? '');
    _bioCtrl = TextEditingController(text: widget.profile.bio ?? '');
    _selectedAvatarId = widget.profile.avatarId;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _bioCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });

    final err = await ref
        .read(authControllerProvider.notifier)
        .updateProfileDetails(
          displayName: _nameCtrl.text,
          bio: _bioCtrl.text,
          avatarId: _selectedAvatarId,
        );

    if (!mounted) return;
    if (err != null) {
      setState(() {
        _saving = false;
        _error = err;
      });
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottomInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text('Edit Profile', style: textTheme.titleLarge),
                  const Spacer(),
                  Text(
                    '@${widget.profile.username}',
                    style: AppTypography.mutedBodyMedium(context),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'Choose your loft badge',
                style: textTheme.titleSmall,
              ),
              const SizedBox(height: 10),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: kPigeonAvatarPresets.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 4,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 0.92,
                ),
                itemBuilder: (context, index) {
                  final preset = kPigeonAvatarPresets[index];
                  final selected = preset.id == _selectedAvatarId;
                  return InkWell(
                    borderRadius: AppRadii.callout,
                    onTap: _saving
                        ? null
                        : () => setState(() => _selectedAvatarId = preset.id),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(
                        vertical: 6,
                        horizontal: 4,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: AppRadii.callout,
                        color: selected
                            ? preset.accentColor.withValues(alpha: 0.16)
                            : AppColors.of(context).surfaceTintSubtle,
                        border: Border.all(
                          color: selected
                              ? preset.accentColor
                              : AppColors.of(context).borderSubtle,
                          width: selected ? 2.5 : 1.5,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          PigeonAvatarBadge(
                            avatarId: preset.id,
                            radius: 20,
                            showBorder: selected,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            preset.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: AppTypography.microLabel(
                              context,
                              color: selected
                                  ? preset.accentColor
                                  : AppColors.of(context).inkSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 18),
              TextField(
                controller: _nameCtrl,
                maxLength: 50,
                textInputAction: TextInputAction.next,
                enabled: !_saving,
                decoration: const InputDecoration(
                  labelText: 'Display name',
                  hintText: 'e.g. Alex Mercer',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _bioCtrl,
                maxLength: 160,
                maxLines: 3,
                minLines: 2,
                enabled: !_saving,
                decoration: const InputDecoration(
                  labelText: 'Bio',
                  hintText: 'Tell friends about your loft or favorite routes...',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: AppTypography.errorCaption(scheme),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Save Profile'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
