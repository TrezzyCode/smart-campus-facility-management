# Smart Campus Database Design

Status: Draft for Phase 0 review  
Database: PostgreSQL on Supabase Free

## 1. Relationship overview

```mermaid
erDiagram
  AUTH_USERS ||--|| PROFILES : owns
  PROFILES ||--o{ BOOKINGS : requests
  FACILITIES ||--o{ BOOKINGS : reserved_for
  PROFILES ||--o{ MAINTENANCE_REQUESTS : reports
  FACILITIES ||--o{ MAINTENANCE_REQUESTS : affects
  MAINTENANCE_REQUESTS ||--o{ MAINTENANCE_UPDATES : records
  MAINTENANCE_REQUESTS ||--o{ MAINTENANCE_ATTACHMENTS : contains
  FACILITIES ||--o{ SCHEDULES : hosts
  SCHEDULES ||--o{ ATTENDANCE_SESSIONS : opens
  FACILITIES ||--o{ ATTENDANCE_SESSIONS : occurs_at
  ATTENDANCE_SESSIONS ||--o{ ATTENDANCE_RECORDS : contains
  PROFILES ||--o{ ATTENDANCE_RECORDS : checks_in
  CONVERSATIONS ||--o{ CONVERSATION_MEMBERS : contains
  PROFILES ||--o{ CONVERSATION_MEMBERS : joins
  CONVERSATIONS ||--o{ MESSAGES : contains
  PROFILES ||--o{ MESSAGES : sends
  MESSAGES ||--o{ MESSAGE_ATTACHMENTS : contains
  PROFILES ||--o{ NOTIFICATIONS : receives
  PROFILES ||--o{ DEVICE_TOKENS : registers
```

## 2. Shared conventions

- Primary keys use UUID.
- Timestamps use `timestamptz` in UTC.
- Every mutable operational record includes `created_at` and `updated_at`.
- Status values use PostgreSQL enums or checked text values.
- User references point to `profiles.id`, which matches `auth.users.id`.
- Records are archived or cancelled when history is important; destructive deletion is restricted.

## 3. Tables

### profiles

| Column | Type | Rules |
| --- | --- | --- |
| id | uuid | PK, references `auth.users.id` |
| email | text | Required, normalized, unique |
| full_name | text | Required |
| role | campus_role | student, staff, admin |
| student_id | text | Unique when present |
| staff_id | text | Unique when present |
| department | text | Optional |
| avatar_path | text | Optional Storage object path |
| is_active | boolean | Default true |
| created_at | timestamptz | Default now |
| updated_at | timestamptz | Updated automatically |

### facilities

| Column | Type | Rules |
| --- | --- | --- |
| id | uuid | PK |
| name | text | Required |
| building | text | Required |
| floor | text | Optional |
| room_number | text | Required |
| capacity | integer | Greater than zero |
| equipment | text[] | Default empty array |
| description | text | Optional |
| status | facility_status | available, maintenance, closed |
| opening_time | time | Optional |
| closing_time | time | Optional |
| created_by | uuid | Staff/admin profile |
| created_at | timestamptz | Default now |
| updated_at | timestamptz | Updated automatically |

Unique candidate: `(building, room_number)`.

### bookings

| Column | Type | Rules |
| --- | --- | --- |
| id | uuid | PK |
| facility_id | uuid | Required FK |
| requester_id | uuid | Required student/profile FK |
| starts_at | timestamptz | Required |
| ends_at | timestamptz | Must be later than starts_at |
| purpose | text | Required |
| attendee_count | integer | Positive and not above capacity |
| status | booking_status | pending, approved, rejected, cancelled, completed |
| decision_by | uuid | Staff/admin profile |
| decision_note | text | Required for rejection when policy demands it |
| decided_at | timestamptz | Optional |
| created_at | timestamptz | Default now |
| updated_at | timestamptz | Updated automatically |

The database must enforce that active bookings for the same facility do not overlap. The implementation should use a PostgreSQL exclusion constraint or a transactional server function rather than a client-only check.

### maintenance_requests

| Column | Type | Rules |
| --- | --- | --- |
| id | uuid | PK |
| ticket_number | bigint | Generated, unique |
| requester_id | uuid | Required profile FK |
| facility_id | uuid | Optional FK when the location is not registered |
| location_text | text | Required fallback location |
| category | maintenance_category | Required |
| priority | maintenance_priority | low, medium, high, emergency |
| title | text | Required |
| description | text | Required |
| status | maintenance_status | submitted, assigned, in_progress, resolved, closed, reopened |
| assigned_to | uuid | Optional staff profile |
| resolved_at | timestamptz | Optional |
| closed_at | timestamptz | Optional |
| created_at | timestamptz | Default now |
| updated_at | timestamptz | Updated automatically |

### maintenance_updates

| Column | Type | Rules |
| --- | --- | --- |
| id | uuid | PK |
| request_id | uuid | Required FK |
| author_id | uuid | Required profile FK |
| old_status | maintenance_status | Optional |
| new_status | maintenance_status | Optional |
| comment | text | Optional but at least status or comment is required |
| created_at | timestamptz | Default now, immutable |

### maintenance_attachments

| Column | Type | Rules |
| --- | --- | --- |
| id | uuid | PK |
| request_id | uuid | Required FK |
| uploaded_by | uuid | Required profile FK |
| object_path | text | Required, unique |
| mime_type | text | Images only for first release |
| size_bytes | bigint | Enforce project limit |
| created_at | timestamptz | Default now |

### schedules

| Column | Type | Rules |
| --- | --- | --- |
| id | uuid | PK |
| title | text | Required |
| details | text | Optional |
| facility_id | uuid | Optional FK |
| starts_at | timestamptz | Required |
| ends_at | timestamptz | Required and later than starts_at |
| audience_roles | campus_role[] | Required |
| recurrence_rule | text | Optional future recurrence support |
| status | schedule_status | published, cancelled |
| created_by | uuid | Staff/admin profile |
| created_at | timestamptz | Default now |
| updated_at | timestamptz | Updated automatically |

### attendance_sessions

| Column | Type | Rules |
| --- | --- | --- |
| id | uuid | PK and QR session identifier |
| schedule_id | uuid | Optional FK |
| facility_id | uuid | Required FK |
| created_by | uuid | Required staff/admin profile |
| manual_code_digest | text | Hash of the six-digit code, never exposed in table reads |
| starts_at | timestamptz | Required |
| expires_at | timestamptz | Required |
| status | attendance_session_status | draft, active, ended, expired |
| created_at | timestamptz | Default now |
| ended_at | timestamptz | Optional |

Student check-in must use a protected database/server function. Students must not receive a list of active manual codes.

### attendance_records

| Column | Type | Rules |
| --- | --- | --- |
| id | uuid | PK |
| session_id | uuid | Required FK |
| student_id | uuid | Required profile FK |
| status | attendance_status | present, late, excused |
| method | attendance_method | qr, manual, staff |
| device_name | text | Optional and privacy reviewed |
| local_ip | inet | Optional and privacy reviewed |
| checked_in_at | timestamptz | Default now |
| corrected_by | uuid | Optional staff/admin profile |
| correction_note | text | Required for staff correction |

Unique constraint: `(session_id, student_id)`.

### conversations

| Column | Type | Rules |
| --- | --- | --- |
| id | uuid | PK |
| type | conversation_type | direct, support, staff |
| title | text | Optional |
| created_by | uuid | Required profile FK |
| created_at | timestamptz | Default now |
| last_message_at | timestamptz | Optional, indexed |

### conversation_members

| Column | Type | Rules |
| --- | --- | --- |
| conversation_id | uuid | Composite PK, FK |
| profile_id | uuid | Composite PK, FK |
| member_role | conversation_member_role | member, moderator |
| joined_at | timestamptz | Default now |
| last_read_at | timestamptz | Optional |
| is_blocked | boolean | Default false |

### messages

| Column | Type | Rules |
| --- | --- | --- |
| id | uuid | PK |
| conversation_id | uuid | Required FK |
| sender_id | uuid | Required profile FK |
| body | text | Required for text messages, length limited |
| reply_to_id | uuid | Optional self-reference |
| created_at | timestamptz | Default now |
| edited_at | timestamptz | Optional |
| deleted_at | timestamptz | Optional soft delete |

### message_attachments

| Column | Type | Rules |
| --- | --- | --- |
| id | uuid | PK |
| message_id | uuid | Required FK |
| uploaded_by | uuid | Required profile FK |
| object_path | text | Required, unique |
| mime_type | text | Allow-listed |
| size_bytes | bigint | Enforce project limit |
| created_at | timestamptz | Default now |

### notifications

| Column | Type | Rules |
| --- | --- | --- |
| id | uuid | PK |
| recipient_id | uuid | Required profile FK |
| type | notification_type | Required |
| title | text | Required |
| body | text | Required |
| entity_type | text | Optional deep-link resource type |
| entity_id | uuid | Optional deep-link resource id |
| read_at | timestamptz | Optional |
| push_status | push_status | pending, sent, failed, skipped |
| created_at | timestamptz | Default now |

### device_tokens

| Column | Type | Rules |
| --- | --- | --- |
| id | uuid | PK |
| profile_id | uuid | Required FK |
| token | text | Required, unique |
| platform | text | android for first release |
| last_seen_at | timestamptz | Default now |
| disabled_at | timestamptz | Optional |

### audit_logs

| Column | Type | Rules |
| --- | --- | --- |
| id | bigint | Generated PK |
| actor_id | uuid | Optional profile FK |
| action | text | Required |
| entity_type | text | Required |
| entity_id | uuid | Optional |
| metadata | jsonb | Safe non-secret details |
| created_at | timestamptz | Default now, immutable |

## 4. RLS policy goals

| Table group | Policy goal |
| --- | --- |
| profiles | Users read/update allowed own fields; admin manages roles and activation |
| facilities | Authenticated users read; authorized staff/admin write |
| bookings | Student owns request; staff/admin review; decisions use validated server operation |
| maintenance | Student owns request; assigned/authorized staff update; history remains visible to owner |
| schedules | Authenticated users read relevant published rows; staff/admin write |
| attendance | Student inserts only through check-in function; session owner/admin reads records |
| conversations/messages | Membership is required for select and insert |
| notifications | Recipient reads/marks own rows; trusted server operations create rows |
| device_tokens | User manages own tokens; server can disable invalid tokens |
| audit_logs | Trusted functions insert; admin reads; clients cannot update/delete |

Each table requires explicit allow and deny tests for anonymous, student, staff and admin identities before the corresponding feature is considered complete.

## 5. Index plan

- `bookings(facility_id, starts_at, ends_at, status)`
- `bookings(requester_id, created_at desc)`
- `maintenance_requests(requester_id, created_at desc)`
- `maintenance_requests(assigned_to, status, created_at desc)`
- `schedules(starts_at, audience_roles)`
- `attendance_sessions(facility_id, status, expires_at)`
- `attendance_records(session_id, checked_in_at)`
- `conversation_members(profile_id, conversation_id)`
- `messages(conversation_id, created_at desc)`
- `notifications(recipient_id, read_at, created_at desc)`

## 6. Phase 1 migration order

1. Extensions, enum types and timestamp helper.
2. Profiles and role-assignment controls.
3. Facilities and bookings with conflict protection.
4. Maintenance tables and Storage policies.
5. Schedules and notifications.
6. Attendance tables and secure check-in function.
7. Conversation and message tables.
8. Device tokens and push function integration.
9. Audit log triggers/functions.
10. RLS tests and repeatable demo seed data.


