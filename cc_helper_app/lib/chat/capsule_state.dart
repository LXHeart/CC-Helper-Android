/// Whether attachment actions are available in the composer.
const bool kAttachmentsEnabled = false;

/// The attachment source represented by a composer action.
enum AttachmentSource {
  /// Capture a new photo with the camera.
  camera,

  /// Select an existing photo from the gallery.
  gallery,

  /// Select a supported local file.
  file,
}

/// The action displayed in the capsule's right-hand slot.
enum CapsuleRightSlot {
  /// Show the attachment action while the draft is empty.
  attach,

  /// Show the send action once the draft contains text.
  send,
}

/// Resolves the capsule's right-hand action from whether its draft has text.
CapsuleRightSlot resolveRightSlot({required bool hasText}) {
  return hasText ? CapsuleRightSlot.send : CapsuleRightSlot.attach;
}
