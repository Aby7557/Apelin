#!/usr/bin/env python3
"""Static contract checks for UIKit image-import bounds; not an iOS runtime test."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / "Apelin/Interface/Chats/Composer/ComposerAttachmentImport.swift").read_text(encoding="utf-8")


class ComposerImageImportContractTests(unittest.TestCase):
    def test_photo_picker_loads_file_representation(self):
        self.assertIn("loadFileRepresentation(forTypeIdentifier: UTType.image.identifier)", SOURCE)
        self.assertNotIn("loadObject(ofClass: UIImage.self)", SOURCE)

    def test_file_images_use_metadata_and_bounded_imageio_thumbnail(self):
        self.assertIn("CGImageSourceCopyPropertiesAtIndex", SOURCE)
        self.assertIn("kCGImagePropertyPixelWidth", SOURCE)
        self.assertIn("kCGImagePropertyPixelHeight", SOURCE)
        self.assertIn("CGImageSourceCreateThumbnailAtIndex", SOURCE)
        self.assertIn("kCGImageSourceThumbnailMaxPixelSize: maximumImageEdge", SOURCE)
        self.assertIn("width <= 100_000_000 / height", SOURCE)
        self.assertIn("maximumImageEdge = 4096", SOURCE)

    def test_normalized_image_is_encoded_as_jpeg_and_byte_bounded(self):
        self.assertIn("CGImageDestinationCreateWithData(output, UTType.jpeg.identifier", SOURCE)
        self.assertIn("CGImageDestinationFinalize(jpegDestination)", SOURCE)
        self.assertIn("output.length <= ComposerBehavior.maxAttachmentBytes", SOURCE)
        self.assertIn("+ \".jpeg\"", SOURCE)

    def test_image_encoding_is_detached_and_nonimages_are_preserved(self):
        self.assertIn("Task.detached(priority: .userInitiated)", SOURCE)
        self.assertNotIn("UIImage(data:", SOURCE)
        self.assertIn("Data(contentsOf: source, options: .mappedIfSafe)", SOURCE)
        self.assertIn("isImage: false", SOURCE)


if __name__ == "__main__":
    unittest.main()
