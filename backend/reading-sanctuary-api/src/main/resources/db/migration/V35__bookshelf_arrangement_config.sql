-- =====================================================================
-- V35: Additive 3D Bookshelf Arrangement & Customization Configuration
-- Backward-compatible: nullable TEXT column; old clients ignore it.
-- Keep this column during an application rollback to preserve saved arrangements.
-- =====================================================================

ALTER TABLE bookshelves
ADD COLUMN IF NOT EXISTS arrangement_config TEXT;
