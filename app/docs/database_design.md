# Database overview

Supabase PostgreSQL stores profiles, room bookings, maintenance reports, class
schedules/enrolments, attendance occurrences/records/corrections, announcements,
messages, read state and notification queues. Storage holds uploaded attachments.

Foreign keys and constraints connect records; protected database functions own
mutations and Row Level Security controls reads. A student sees enrolled courses;
teachers manage only courses they own. Private chat is participant-scoped and
Admin community moderation does not grant private conversation access.

Bookings use campus time and serialize room changes. Cancellation retains history.
Maintenance owners can modify only submitted reports. Attendance snapshots retain
original evidence when an owner corrects effective status. Notifications and read
receipts are recipient-scoped. Apply the complete ordered migration history to
create a fresh schema; do not reconstruct it from an illustrative ERD alone.

[Schema diagram](UNISERVE_ERD_FOR_SUBMISSION.png)
