-- Run individually in Supabase SQL Editor as an organizer.
-- 1. RSVP summary
select count(*) as total_responses,
       count(*) filter (where attend) as attending,
       count(*) filter (where not attend) as not_attending
from public.da_rsvps;

-- 2. Guest list (private; do not publish/export to public GitHub)
select name,phone,case when attend then 'Ирнэ' else 'Ирэхгүй' end as attendance,
       case when attend then lucky_no end as lucky_no,updated_at
from public.da_rsvps order by attend desc,name;

-- 3. Eligible lucky-draw list
select lucky_no,name from public.da_rsvps where attend order by lucky_no;

-- 4. Wish management (use Table Editor to delete unwanted entries)
select id,name,message,created_at from public.da_wishes order by created_at;
