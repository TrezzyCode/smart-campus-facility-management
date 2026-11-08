begin;

do $$
declare
  missing_emails text;
begin
  select string_agg(required.email, ', ' order by required.email)
  into missing_emails
  from (
    values
      ('student.demo@smartcampus.test'),
      ('staff.demo@smartcampus.test'),
      ('admin.demo@smartcampus.test')
  ) as required(email)
  left join public.profiles as profile on profile.email = required.email
  where profile.id is null;

  if missing_emails is not null then
    raise exception 'Missing profiles for: %. Create the Auth users first.', missing_emails;
  end if;
end
$$;

update public.profiles
set full_name = 'Student Demo',
    role = 'student',
    student_id = 'STU-DEMO-001',
    staff_id = null,
    department = 'Demo Department',
    is_active = true
where email = 'student.demo@smartcampus.test';

update public.profiles
set full_name = 'Staff Demo',
    role = 'staff',
    student_id = null,
    staff_id = 'STF-DEMO-001',
    department = 'Facilities Management',
    is_active = true
where email = 'staff.demo@smartcampus.test';

update public.profiles
set full_name = 'Admin Demo',
    role = 'admin',
    student_id = null,
    staff_id = 'ADM-DEMO-001',
    department = 'Campus Administration',
    is_active = true
where email = 'admin.demo@smartcampus.test';

commit;

select
  email,
  full_name,
  role,
  student_id,
  staff_id,
  department,
  is_active
from public.profiles
where email in (
  'student.demo@smartcampus.test',
  'staff.demo@smartcampus.test',
  'admin.demo@smartcampus.test'
)
order by role, email;
