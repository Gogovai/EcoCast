-- Submit a creator application through a narrow, user-scoped RPC.
-- This keeps applicants from changing review-only fields or approving
-- their own application while allowing a draft to transition to submitted.
create or replace function public.submit_creator_application()
returns public.creator_applications
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_user_id uuid := auth.uid();
    v_application public.creator_applications;
begin
    if v_user_id is null then
        raise exception 'Authentication is required to submit a creator application.';
    end if;

    update public.creator_applications as application
    set status = 'submitted',
        updated_at = pg_catalog.now()
    where application.user_id = v_user_id
      and application.status = 'draft'
      and pg_catalog.length(pg_catalog.btrim(application.legal_name)) > 0
      and pg_catalog.length(pg_catalog.btrim(application.display_name)) > 0
      and pg_catalog.length(pg_catalog.btrim(application.category)) > 0
      and application.creator_agreement_accepted
      and application.tos_accepted
      and application.privacy_policy_accepted
      and exists (
          select 1
          from public.legal_documents as document
          join public.user_legal_acceptances as acceptance
            on acceptance.document_id = document.document_id
          where acceptance.user_id = v_user_id
            and document.document_type::text = 'creator_agreement'
            and document.is_active
            and document.version = application.creator_agreement_version
      )
      and exists (
          select 1
          from public.legal_documents as document
          join public.user_legal_acceptances as acceptance
            on acceptance.document_id = document.document_id
          where acceptance.user_id = v_user_id
            and document.document_type::text = 'terms_of_service'
            and document.is_active
            and document.version = application.tos_version
      )
      and exists (
          select 1
          from public.legal_documents as document
          join public.user_legal_acceptances as acceptance
            on acceptance.document_id = document.document_id
          where acceptance.user_id = v_user_id
            and document.document_type::text = 'privacy_policy'
            and document.is_active
            and document.version = application.privacy_policy_version
      )
    returning * into v_application;

    if not found then
        raise exception 'Complete the required fields and agreements before submitting.';
    end if;

    return v_application;
end;
$$;

revoke all on function public.submit_creator_application() from public;
revoke all on function public.submit_creator_application() from anon;
grant execute on function public.submit_creator_application() to authenticated;
