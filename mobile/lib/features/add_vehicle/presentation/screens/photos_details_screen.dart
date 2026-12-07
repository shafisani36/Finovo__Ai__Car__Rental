import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:rental_car/app/theme/app_colors.dart';
import 'package:rental_car/app/theme/app_text_theme.dart';
import 'package:rental_car/core/widgets/app_text_field.dart';
import 'package:rental_car/core/widgets/custom_button.dart';
import 'package:rental_car/features/add_vehicle/data/add_vehicle_repository.dart';
import 'package:rental_car/features/add_vehicle/models/add_vehicle_draft.dart';
import 'package:rental_car/features/add_vehicle/presentation/widgets/form_card.dart';
import 'package:rental_car/features/add_vehicle/presentation/vehicle_photo_validation.dart';

import '../widgets/add_vehicle_scaffold.dart';
import 'review_publish_screen.dart';

class PhotosDetailsScreen extends StatefulWidget {
  const PhotosDetailsScreen({super.key, required this.draft});

  final AddVehicleDraft draft;

  @override
  State<PhotosDetailsScreen> createState() => _PhotosDetailsScreenState();
}

class _PhotosDetailsScreenState extends State<PhotosDetailsScreen> {
  static const _maxPhotoBytes = 10 * 1024 * 1024;
  static const _maxUploadBytes = 36 * 1024 * 1024;

  final _picker = ImagePicker();
  final _notesController = TextEditingController();
  bool _isPublicCatalog = true;

  @override
  void initState() {
    super.initState();
    _notesController.text = widget.draft.notes;
    _isPublicCatalog = widget.draft.isPublicCatalog;
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _choosePhotos() async {
    final remaining = 6 - widget.draft.totalPhotoCount;
    if (remaining <= 0) {
      _showMessage('A maximum of 6 photos can be added.');
      return;
    }

    try {
      final selected = await _picker.pickMultiImage(
        limit: remaining,
        imageQuality: 85,
        maxWidth: 2048,
      );
      if (!mounted || selected.isEmpty) return;
      if (selected.length > remaining) {
        _showMessage('A maximum of 6 photos can be added.');
        return;
      }

      final additions = <PickedVehiclePhoto>[];
      var totalBytes = widget.draft.photos.fold<int>(
        0,
        (total, photo) => total + photo.bytes.length,
      );
      for (final image in selected) {
        final fileLength = await image.length();
        if (!mounted) return;
        if (fileLength > _maxPhotoBytes) {
          _showMessage('${image.name} exceeds the 10 MB limit.');
          return;
        }
        if (totalBytes + fileLength > _maxUploadBytes) {
          _showMessage('Selected photos exceed the upload size limit.');
          return;
        }

        final bytes = await image.readAsBytes();
        if (!mounted) return;
        if (bytes.length > _maxPhotoBytes) {
          _showMessage('${image.name} exceeds the 10 MB limit.');
          return;
        }
        if (totalBytes + bytes.length > _maxUploadBytes) {
          _showMessage('Selected photos exceed the upload size limit.');
          return;
        }
        final mimeType = vehiclePhotoMimeType(bytes);
        if (mimeType == null) {
          _showMessage('${image.name} is not a valid PNG, JPG, or WEBP image.');
          return;
        }
        totalBytes += bytes.length;
        additions.add(
          PickedVehiclePhoto(
            bytes: bytes,
            name: image.name,
            mimeType: mimeType,
          ),
        );
      }

      if (!mounted) return;
      setState(() {
        if (widget.draft.totalPhotoCount == 0) {
          widget.draft.primaryPhotoIndex = 0;
        }
        widget.draft.photos.addAll(additions);
        widget.draft.uploadedPhotos = null;
        widget.draft.photosChanged = true;
        if (widget.draft.isEdit) {
          widget.draft.hasUnsavedChanges = true;
        }
      });
    } catch (_) {
      if (mounted) {
        _showMessage('Could not read the selected photos. Please try again.');
      }
    }
  }

  void _removePhoto(int index) {
    setState(() {
      final existingCount = widget.draft.existingPhotos.length;
      if (index < existingCount) {
        widget.draft.existingPhotos.removeAt(index);
      } else {
        widget.draft.photos.removeAt(index - existingCount);
      }
      if (widget.draft.primaryPhotoIndex == index) {
        widget.draft.primaryPhotoIndex = 0;
      } else if (widget.draft.primaryPhotoIndex > index) {
        widget.draft.primaryPhotoIndex--;
      }
      widget.draft.uploadedPhotos = null;
      widget.draft.photosChanged = true;
      if (widget.draft.isEdit) widget.draft.hasUnsavedChanges = true;
    });
  }

  void _setPrimaryPhoto(int index) {
    setState(() {
      widget.draft.primaryPhotoIndex = index;
      widget.draft.photosChanged = true;
      if (widget.draft.isEdit) widget.draft.hasUnsavedChanges = true;
    });
  }

  void _continue() {
    if (widget.draft.totalPhotoCount < 4) {
      _showMessage('Add at least 4 vehicle photos to continue.');
      return;
    }
    if (widget.draft.totalPhotoCount > 6) {
      _showMessage('A maximum of 6 vehicle photos can be added.');
      return;
    }
    _saveDraft();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ReviewPublishScreen(draft: widget.draft),
      ),
    );
  }

  void _saveDraft() {
    widget.draft
      ..notes = _notesController.text.trim()
      ..isPublicCatalog = _isPublicCatalog;
  }

  void _goBack() {
    _saveDraft();
    Navigator.of(context).pop();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red.shade700),
    );
  }

  @override
  Widget build(BuildContext context) {
    final draft = widget.draft;
    final photoCount = draft.totalPhotoCount;
    return AddVehicleScaffold(
      title: 'Photos & Details',
      step: 4,
      onBack: _goBack,
      onSystemPop: _saveDraft,
      primaryLabel: draft.isEdit ? 'Review & Save' : 'Review & Publish',
      onPrimary: _continue,
      child: Column(
        children: [
          FormCard(
            title: 'Photos',
            subtitle: 'Keep 4 to 6 high-quality vehicle photos',
            icon: Icons.image_outlined,
            child: Column(
              children: [
                Container(
                  height: 170,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: AppColors.primary10,
                    border: Border.all(color: AppColors.primary),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.file_upload_outlined,
                        color: AppColors.primary,
                        size: 30,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Choose photos from your device',
                        style: AppTextStyles.subtitle3,
                      ),
                      const Text(
                        'PNG, JPG or WEBP (max 10MB each)',
                        style: TextStyle(
                          fontSize: 10,
                          color: AppColors.textSecondary,
                          fontWeight: .w600,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Padding(
                        padding: const .symmetric(horizontal: 12),
                        child: CustomButton(
                          label: "Choose file",
                          onPressed: _choosePhotos,
                          variant: .outlined,
                        ),
                      ),
                    ],
                  ),
                ),
                if (photoCount > 0) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 92,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: photoCount,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final isExisting = index < draft.existingPhotos.length;
                        final image = isExisting
                            ? Image.network(
                                draft.existingPhotos[index].url,
                                width: 92,
                                height: 92,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => const SizedBox(
                                  width: 92,
                                  height: 92,
                                  child: Icon(Icons.broken_image_outlined),
                                ),
                              )
                            : Image.memory(
                                draft
                                    .photos[index - draft.existingPhotos.length]
                                    .bytes,
                                width: 92,
                                height: 92,
                                fit: BoxFit.cover,
                              );
                        final isPrimary = index == draft.primaryPhotoIndex;
                        return Stack(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: image,
                            ),
                            Positioned(
                              top: 2,
                              right: 2,
                              child: IconButton(
                                tooltip: 'Remove photo ${index + 1}',
                                onPressed: () => _removePhoto(index),
                                constraints: const BoxConstraints.tightFor(
                                  width: 44,
                                  height: 44,
                                ),
                                padding: EdgeInsets.zero,
                                style: IconButton.styleFrom(
                                  backgroundColor: AppColors.white,
                                  foregroundColor: Colors.red,
                                ),
                                icon: const Icon(Icons.close, size: 17),
                              ),
                            ),
                            Positioned(
                              bottom: 1,
                              left: 1,
                              child: InkWell(
                                onTap: () => _setPrimaryPhoto(index),
                                borderRadius: BorderRadius.circular(6),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isPrimary
                                        ? AppColors.primary
                                        : AppColors.white,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    isPrimary ? 'Primary' : 'Set primary',
                                    style: TextStyle(
                                      color: isPrimary
                                          ? AppColors.white
                                          : AppColors.textPrimary,
                                      fontSize: 8,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '$photoCount of 4-6 photos selected',
                    style: AppTextStyles.subtitle3.copyWith(
                      color: photoCount >= 4
                          ? AppColors.textSecondary
                          : AppColors.red,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          FormCard(
            title: 'Description',
            subtitle: 'Add notes and additional features',
            icon: Icons.notes_outlined,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppTextField(
                  hint: 'Condition, history, standout features...',
                  label: "Notes",
                  controller: _notesController,
                  maxLines: 4,
                  onChanged: (_) {
                    if (draft.isEdit) {
                      draft
                        ..notes = _notesController.text
                        ..hasUnsavedChanges = true;
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          FormCard(
            title: 'Public Catalog',
            subtitle: 'Visibility settings for customers',
            icon: Icons.public,
            child: Material(
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Show in public catalog',
                  style: AppTextStyles.subtitle3,
                ),
                value: _isPublicCatalog,
                onChanged: (value) => setState(() {
                  _isPublicCatalog = value;
                  if (draft.isEdit) {
                    draft
                      ..isPublicCatalog = value
                      ..hasUnsavedChanges = true;
                  }
                }),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
