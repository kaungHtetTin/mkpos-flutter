part of 'shop_configuration.dart';

extension _ShopMedia on _ConfigurationState {
  Uint8List? currentImage() {
    final raw = data[logo ? 'receipt_logo_data_url' : 'cover_data_url'];
    if (raw is! String || !raw.startsWith('data:image/')) return null;
    try {
      return UriData.parse(raw).contentAsBytes();
    } on FormatException {
      return null;
    }
  }

  Future<void> chooseImage({bool payment = false}) => run(() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file == null || !active) return;
    final max = payment
        ? 4096
        : logo
        ? 2400
        : 4800;
    final limit = payment
        ? 5120
        : logo
        ? 512
        : 2048;
    if (await file.length() > limit * 1024) {
      throw ApiException("${t('Maximum file size')} · $limit KB");
    }
    final bytes = await file.readAsBytes();
    final extension = bytes.length < 12
        ? null
        : bytes[0] == 255 && bytes[1] == 216
        ? 'jpg'
        : bytes[0] == 137 && bytes[1] == 80
        ? 'png'
        : ascii.decode(bytes.sublist(8, 12), allowInvalid: true) == 'WEBP'
        ? 'webp'
        : null;
    if (extension == null) {
      throw ApiException(t('Choose a PNG, JPG or WebP image.'));
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    try {
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      try {
        if (descriptor.width > max || descriptor.height > max) {
          throw ApiException('${t('Maximum dimensions')} · $max × $max px');
        }
      } finally {
        descriptor.dispose();
      }
    } finally {
      buffer.dispose();
    }
    if (!active) return;
    mediaUndo?.cancel();
    image = bytes;
    fileName =
        '${payment
            ? 'proof'
            : logo
            ? 'logo'
            : 'cover'}.$extension';
    removed = false;
    dirty = true;
  });
  Future<void> saveImage() => run(() async {
    if (!dirty || !writable) return;
    if (removed) {
      await request(
        logo ? '/settings/logo' : '/shop-admin/cover',
        method: 'DELETE',
      );
    } else if (image != null && fileName != null) {
      if (logo) {
        await api.uploadShopLogo(fileName!, image!);
      } else {
        await api.uploadShopCover(fileName!, image!);
      }
    }
    if (active && logo) await c.w.refresh();
    if (active) back(true);
  });
  Future<void> removeMedia() async {
    if (!await confirm(
          logo ? 'Remove logo' : 'Remove cover',
          'Save changes to confirm removal.',
          'Remove',
        ) ||
        !active) {
      return;
    }
    update(() {
      image = null;
      fileName = null;
      dirty = removed = currentImage() != null;
      mediaUndo?.cancel();
      if (removed) {
        // Expiry hides only the shortcut. Deletion still requires Save.
        mediaUndo = Timer(mkUndoDuration, () => update(() => mediaUndo = null));
      }
    });
  }

  List<Widget> branding() => [
    if (logo)
      panel('Your business logo', [
        hint(
          'This logo is your shared business identity. It will be used on POS receipts and your online storefront.',
        ),
        hint('Only the shop owner can change the business logo.'),
      ], icon: MkIcons.shop),
    panel('', [
      if (image != null)
        Align(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(MkRadius.control),
            child: SizedBox(
              width: logo ? 136 : double.infinity,
              height: logo ? 136 : 164,
              child: Image.memory(
                image!,
                fit: logo ? BoxFit.contain : BoxFit.cover,
                cacheWidth: 720,
                errorBuilder: (_, _, _) => const MkIcon(MkIcons.imageBroken),
              ),
            ),
          ),
        )
      else
        MkEmptyState(
          icon: MkIcons.imageSquare,
          title: t(
            removed
                ? (logo ? 'Logo will be removed' : 'Cover will be removed')
                : (logo ? 'No logo yet' : 'No cover image yet'),
          ),
          message: t(
            removed
                ? 'Save changes to confirm removal.'
                : logo
                ? 'Choose a business logo.'
                : 'Choose a cover image for your customer shop.',
          ),
        ),
      if (writable)
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            button(
              logo
                  ? (image == null ? 'Choose logo' : 'Replace logo')
                  : (image == null ? 'Choose image' : 'Replace'),
              chooseImage,
              icon: MkIcons.imageSquare,
            ),
            if (removed && mediaUndo != null)
              button(
                'Undo removal',
                () => update(() {
                  mediaUndo?.cancel();
                  image = currentImage();
                  removed = dirty = false;
                }),
                icon: MkIcons.arrowUUpLeft,
              )
            else if (!removed)
              MkButton(
                label: t(logo ? 'Remove logo' : 'Remove'),
                icon: MkIcons.delete,
                variant: MkButtonVariant.dangerGhost,
                onPressed: busy || image == null ? null : removeMedia,
              ),
          ],
        ),
    ]),
    panel('Image requirements', [
      hint('PNG, JPG or WebP format'),
      hint("${t('Maximum file size')} · ${logo ? '512 KB' : '2 MB'}"),
      hint(
        "${t('Maximum dimensions')} · ${logo ? '2400 × 2400' : '4800 × 4800'} px",
      ),
      if (logo) hint('Square image recommended for best results'),
    ], icon: MkIcons.info),
  ];
  Future<void> locate() => run(() async {
    if (!owner) return;
    denied = false;
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw ApiException(t('Enable device location and retry.'));
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (![
      LocationPermission.whileInUse,
      LocationPermission.always,
    ].contains(permission)) {
      denied = true;
      throw ApiException(
        t('Allow location access in your device settings, then try again.'),
      );
    }
    if (!active) return;
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );
      if (!active || !owner) return;
      data = await request(
        endpoint,
        method: 'POST',
        body: {
          'latitude': pos.latitude,
          'longitude': pos.longitude,
          'accuracy': pos.accuracy,
        },
      );
      notice = t('Shop location saved.');
      widget.onLocationSaved?.call();
    } on TimeoutException {
      throw ApiException(t('Location request timed out'));
    }
  });
  List<Widget> location() {
    final saved = shopFlag(data['submitted']), point = _map(data['location']);
    return [
      panel(
        denied
            ? 'Location access denied'
            : saved
            ? 'Location is set'
            : 'Set your shop location',
        [
          hint(
            denied
                ? 'Allow location access in your device settings, then try again.'
                : saved
                ? 'Your shop’s public location is saved.'
                : 'Turn on GPS while you’re at your shop.',
          ),
          if (point.isNotEmpty) ...[
            const Divider(height: 1),
            heading('Coordinates'),
            Text(
              "${saleNumber(point['latitude']).toStringAsFixed(4)}, ${saleNumber(point['longitude']).toStringAsFixed(4)}",
            ),
            heading('Last updated'),
            Text(
              point['captured_at'] == null
                  ? t('Not available')
                  : c.date(point['captured_at']),
            ),
          ],
          MkNotice(
            message: t(
              'Only the owner can save this device’s GPS location. Your exact coordinates are public.',
            ),
            tone: MkTone.warning,
          ),
          MkButton(
            label: t(
              denied
                  ? 'Try again'
                  : saved
                  ? 'Update location'
                  : 'Allow location and save',
            ),
            icon: MkIcons.crosshair,
            busy: busy,
            busyLabel: t('Getting current location...'),
            onPressed: locate,
          ),
          if (denied) button('Open app settings', Geolocator.openAppSettings),
        ],
        icon: denied ? MkIcons.mapPinLine : MkIcons.mapPin,
      ),
      panel('Need help?', [
        for (final (title, help) in [
          (
            'Location permission denied',
            'Allow location access for this app in your phone settings.',
          ),
          (
            'Location unavailable',
            'Make sure GPS is turned on and you are outdoors or near a window.',
          ),
          (
            'Location request timed out',
            'Wait for a stronger GPS signal and try again.',
          ),
        ])
          ExpansionTile(
            key: PageStorageKey('location-help-$title'),
            tilePadding: EdgeInsets.zero,
            title: heading(title),
            children: [hint(help)],
          ),
      ]),
    ];
  }
}
