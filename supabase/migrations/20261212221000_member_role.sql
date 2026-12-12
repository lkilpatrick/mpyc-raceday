-- Member is selected when an administrator approves a verified applicant.
-- Keep signup, unlinked Clubspot roster rows and existing role sets unchanged.
alter type public.app_role add value if not exists 'member';
