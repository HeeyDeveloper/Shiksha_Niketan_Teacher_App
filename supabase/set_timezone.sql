-- Set the database timezone to Kolkata
ALTER DATABASE postgres SET timezone TO 'Asia/Kolkata';

-- Verify the change
SHOW timezone;
