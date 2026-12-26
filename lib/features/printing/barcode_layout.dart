const barcodeFormats = {
  'sheet_a4_3x8': 'A4 · 63.5 × 33.9 mm · 24 stickers',
  'sheet_a4_4x10': 'A4 · 48 × 25 mm · 40 stickers',
  'roll_40x30': 'Thermal roll · 40 × 30 mm',
  'roll_50x30': 'Thermal roll · 50 × 30 mm',
  'roll_60x40': 'Thermal roll · 60 × 40 mm',
  'custom_sheet': 'Custom sticker sheet',
  'custom_roll': 'Custom thermal roll',
};
const barcodeGeometryKeys = [
  'page_width',
  'page_height',
  'label_width',
  'label_height',
  'margin_x',
  'margin_y',
  'gap_x',
  'gap_y',
];
const barcodeLayouts = {
  'sheet_a4_3x8': [210, 297, 63.5, 33.9, 7.25, 12.9, 2.5, 0],
  'sheet_a4_4x10': [210, 297, 48, 25, 6, 23.5, 2, 0],
  'roll_40x30': [40, 30, 40, 30, 0, 0, 0, 0],
  'roll_50x30': [50, 30, 50, 30, 0, 0, 0, 0],
  'roll_60x40': [60, 40, 60, 40, 0, 0, 0, 0],
};
