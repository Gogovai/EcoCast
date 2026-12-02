-- Clients use admin_review_withdrawal, which authorizes and records the decision.
revoke execute on function public.approve_withdrawal(uuid,text), public.reject_withdrawal(uuid,text) from public, anon, authenticated;
