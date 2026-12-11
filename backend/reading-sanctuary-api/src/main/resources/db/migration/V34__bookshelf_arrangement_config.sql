-- =====================================================================
-- V34: Additive 3D Bookshelf Arrangement & Customization Configuration
-- Backward-compatible: nullable TEXT column; old clients ignore it.
-- Rollback: ALTER TABLE bookshelves DROP COLUMN IF EXISTS arrangement_config;
-- =====================================================================

ALTER TABLE bookshelves
ADD COLUMN IF NOT EXISTS arrangement_config TEXT;
