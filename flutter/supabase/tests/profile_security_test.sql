BEGIN;

SELECT plan(9);

SELECT ok(NOT has_column_privilege('authenticated','public.profiles','age_verified','INSERT'),
          'authenticated users cannot insert an age-verified profile');
SELECT ok(NOT has_column_privilege('authenticated','public.profiles','age_verified','UPDATE'),
          'authenticated users cannot self-assert age verification');
SELECT ok(NOT has_column_privilege('authenticated','public.profiles','age_verification_method','UPDATE'),
          'authenticated users cannot change the verification method');
SELECT ok(NOT has_column_privilege('authenticated','public.profiles','age_verified_at','UPDATE'),
          'authenticated users cannot forge verification timestamps');
SELECT ok(NOT has_column_privilege('authenticated','public.profiles','date_of_birth','UPDATE'),
          'authenticated users cannot directly rewrite date of birth');
SELECT ok(NOT has_column_privilege('anon','public.profiles','date_of_birth','SELECT'),
          'anonymous users cannot read date of birth');
SELECT ok(NOT has_column_privilege('authenticated','public.profiles','contact_email','SELECT'),
          'authenticated users cannot read another profile contact email');
SELECT ok(has_column_privilege('authenticated','public.profiles','display_name','UPDATE'),
          'authenticated users can still edit their own public display name');
SELECT ok(has_column_privilege('authenticated','public.profiles','contact_email','UPDATE'),
          'authenticated users can still edit their own private contact email');

SELECT * FROM finish();
ROLLBACK;
