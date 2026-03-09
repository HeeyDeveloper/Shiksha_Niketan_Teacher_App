-- Altering category from ENUM to TEXT to support dynamic category creation from the frontend Add Materials screen.
ALTER TABLE materials ALTER COLUMN category TYPE TEXT USING category::TEXT;
DROP TYPE IF EXISTS inventory_category;
