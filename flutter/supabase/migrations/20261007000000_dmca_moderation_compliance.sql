-- ═════════════════════════════════════════════════════════════════════════════
-- DMCA, Moderation & Compliance Tables
-- Launch-blocking requirements per project proposal §4.3, §6
-- ════════════════════════════════════════════════════════════════════════════

-- ════════════════════════════════════════════════════════════════════════════
-- ENUM TYPES (must be created first, before tables that reference them)
-- ════════════════════════════════════════════════════════════════════════════

do $$ begin
    create type dmca_status as enum (
        'received',
        'under_review',
        'action_taken',
        'counter_notified',
        'restored',
        'closed'
    );
exception when duplicate_object then null; end $$;

do $$ begin
    create type report_content_type as enum (
        'podcast',
        'episode',
        'live_room',
        'comment',
        'creator_profile'
    );
exception when duplicate_object then null; end $$;

do $$ begin
    create type report_reason as enum (
        'copyright',
        'explicit_content',
        'hate_speech',
        'harassment',
        'spam',
        'misinformation',
        'illegal_content',
        'other'
    );
exception when duplicate_object then null; end $$;

do $$ begin
    create type report_status as enum (
        'pending',
        'under_review',
        'action_taken',
        'dismissed',
        'escalated'
    );
exception when duplicate_object then null; end $$;

do $$ begin
    create type verification_status as enum (
        'pending',
        'submitted',
        'approved',
        'rejected',
        'expired'
    );
exception when duplicate_object then null; end $$;

do $$ begin
    create type application_status as enum (
        'draft',
        'submitted',
        'under_review',
        'approved',
        'rejected',
        'requires_changes'
    );
exception when duplicate_object then null; end $$;

do $$ begin
    create type moderation_content_type as enum (
        'podcast',
        'episode',
        'live_room'
    );
exception when duplicate_object then null; end $$;

do $$ begin
    create type auto_screening_status as enum (
        'pending',
        'passed',
        'flagged',
        'error'
    );
exception when duplicate_object then null; end $$;

do $$ begin
    create type moderation_status as enum (
        'pending',
        'auto_approved',
        'under_review',
        'approved',
        'rejected',
        'requires_changes'
    );
exception when duplicate_object then null; end $$;

do $$ begin
    create type moderation_priority as enum (
        'low',
        'normal',
        'high',
        'urgent'
    );
exception when duplicate_object then null; end $$;

do $$ begin
    create type moderation_decision as enum (
        'approve',
        'reject',
        'require_changes'
    );
exception when duplicate_object then null; end $$;

do $$ begin
    create type age_rating as enum (
        'general',
        'teen',
        'mature'
    );
exception when duplicate_object then null; end $$;

do $$ begin
    create type legal_doc_type as enum (
        'creator_agreement',
        'terms_of_service',
        'privacy_policy',
        'community_guidelines',
        'dmca_policy',
        'copyright_policy'
    );
exception when duplicate_object then null; end $$;

do $$ begin
    create type royalty_report_type as enum (
        'soundexchange',
        'ascap',
        'bmi',
        'sesac',
        'global_music_rights'
    );
exception when duplicate_object then null; end $$;

do $$ begin
    create type royalty_report_status as enum (
        'draft',
        'generated',
        'reviewed',
        'submitted',
        'accepted',
        'rejected'
    );
exception when duplicate_object then null; end $$;

-- ════════════════════════════════════════════════════════════════════════════
-- TABLES
-- ════════════════════════════════════════════════════════════════════════════

-- ──────────────────────────────────────────────────────────────────────────────
-- DMCA Takedown Notices
-- ──────────────────────────────────────────────────────────────────────────────
create table if not exists public.dmca_notices (
    id bigserial primary key,
    notice_id uuid not null default gen_random_uuid() unique,
    status dmca_status not null default 'received',
    claimant_name text not null,
    claimant_email text not null,
    claimant_address text,
    claimant_phone text,
    infringed_work_description text not null,
    infringed_work_urls text[] not null default '{}',
    infringing_material_urls text[] not null default '{}',
    good_faith_belief boolean not null default false,
    accuracy_statement boolean not null default false,
    perjury_statement boolean not null default false,
    claimant_signature text not null,
    received_at timestamptz not null default now(),
    processed_at timestamptz,
    processed_by uuid references auth.users(id),
    action_taken text,
    counter_notification_id uuid,
    counter_notification_received_at timestamptz,
    counter_notification_content text,
    counter_notification_signature text,
    counter_notification_consent boolean,
    restoration_deadline timestamptz,
    restored_at timestamptz,
    restored_by uuid references auth.users(id),
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now()
);

create index if not exists idx_dmca_notices_status on public.dmca_notices(status);
create index if not exists idx_dmca_notices_claimant_email on public.dmca_notices(claimant_email);
create index if not exists idx_dmca_notices_received_at on public.dmca_notices(received_at desc);

-- ──────────────────────────────────────────────────────────────────────────────
-- Content Reports (Listener-reported content)
-- ──────────────────────────────────────────────────────────────────────────────
create table if not exists public.content_reports (
    id bigserial primary key,
    report_id uuid not null default gen_random_uuid() unique,
    reporter_id uuid not null references auth.users(id) on delete cascade,
    content_type report_content_type not null,
    content_id uuid not null,
    reason report_reason not null,
    description text,
    status report_status not null default 'pending',
    reviewed_at timestamptz,
    reviewed_by uuid references auth.users(id),
    action_taken text,
    action_details jsonb,
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now()
);

create index if not exists idx_content_reports_status on public.content_reports(status);
create index if not exists idx_content_reports_content on public.content_reports(content_type, content_id);
create index if not exists idx_content_reports_reporter on public.content_reports(reporter_id);

-- ──────────────────────────────────────────────────────────────────────────────
-- Creator Applications (Review queue for creator signup)
-- ──────────────────────────────────────────────────────────────────────────────
create table if not exists public.creator_applications (
    id bigserial primary key,
    application_id uuid not null default gen_random_uuid() unique,
    user_id uuid not null references auth.users(id) on delete cascade unique,
    legal_name text not null,
    display_name text not null,
    category text not null,
    bio text,
    website_url text,
    social_links jsonb not null default '{}',
    verification_status verification_status not null default 'pending',
    verification_document_type text,
    verification_document_url text,
    verification_submitted_at timestamptz,
    verification_reviewed_at timestamptz,
    verification_reviewed_by uuid references auth.users(id),
    verification_notes text,
    creator_agreement_accepted boolean not null default false,
    creator_agreement_version text not null default '1.0',
    creator_agreement_accepted_at timestamptz,
    tos_accepted boolean not null default false,
    tos_version text not null default '1.0',
    tos_accepted_at timestamptz,
    privacy_policy_accepted boolean not null default false,
    privacy_policy_version text not null default '1.0',
    privacy_policy_accepted_at timestamptz,
    status application_status not null default 'submitted',
    reviewed_at timestamptz,
    reviewed_by uuid references auth.users(id),
    rejection_reason text,
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now()
);

create index if not exists idx_creator_applications_status on public.creator_applications(status);
create index if not exists idx_creator_applications_user on public.creator_applications(user_id);

-- ──────────────────────────────────────────────────────────────────────────────
-- Content Moderation Queue (Admin review for uploads)
-- ──────────────────────────────────────────────────────────────────────────────
create table if not exists public.moderation_queue (
    id bigserial primary key,
    queue_id uuid not null default gen_random_uuid() unique,
    content_type moderation_content_type not null,
    content_id uuid not null,
    creator_id uuid not null references auth.users(id) on delete cascade,
    submitted_at timestamptz not null default now(),
    submission_data jsonb not null default '{}',
    auto_screening_status auto_screening_status not null default 'pending',
    auto_screening_results jsonb,
    auto_screened_at timestamptz,
    status moderation_status not null default 'pending',
    priority moderation_priority not null default 'normal',
    assigned_to uuid references auth.users(id),
    reviewed_at timestamptz,
    reviewed_by uuid references auth.users(id),
    decision moderation_decision,
    decision_reason text,
    decision_notes text,
    published_at timestamptz,
    rejected_at timestamptz,
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now()
);

create index if not exists idx_moderation_queue_status on public.moderation_queue(status);
create index if not exists idx_moderation_queue_priority on public.moderation_queue(priority desc, submitted_at);
create index if not exists idx_moderation_queue_creator on public.moderation_queue(creator_id);
create index if not exists idx_moderation_queue_content on public.moderation_queue(content_type, content_id);

-- ──────────────────────────────────────────────────────────────────────────────
-- Explicit Content & Age Gating
-- ──────────────────────────────────────────────────────────────────────────────
alter table public.podcasts
    add column if not exists is_explicit boolean not null default false,
    add column if not exists age_rating age_rating not null default 'general',
    add column if not exists content_warnings text[] not null default '{}';

alter table public.episodes
    add column if not exists is_explicit boolean not null default false,
    add column if not exists age_rating age_rating not null default 'general';

alter table public.live_audio_rooms
    add column if not exists is_explicit boolean not null default false,
    add column if not exists age_rating age_rating not null default 'general';

-- User age verification
alter table public.profiles
    add column if not exists date_of_birth date,
    add column if not exists age_verified boolean not null default false,
    add column if not exists age_verification_method text,
    add column if not exists age_verified_at timestamptz;

-- ──────────────────────────────────────────────────────────────────────────────
-- Creator Agreements & Legal Documents
-- ──────────────────────────────────────────────────────────────────────────────
create table if not exists public.legal_documents (
    id bigserial primary key,
    document_id uuid not null default gen_random_uuid() unique,
    document_type legal_doc_type not null,
    version text not null,
    title text not null,
    content_md text not null,
    content_html text,
    effective_date timestamptz not null default now(),
    expiry_date timestamptz,
    is_active boolean not null default true,
    requires_acceptance boolean not null default true,
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now(),
    unique (document_type, version)
);

create index if not exists idx_legal_documents_active on public.legal_documents(document_type, is_active, effective_date);

-- User acceptance tracking
create table if not exists public.user_legal_acceptances (
    id bigserial primary key,
    user_id uuid not null references auth.users(id) on delete cascade,
    document_id uuid not null references public.legal_documents(document_id) on delete cascade,
    accepted_at timestamptz not null default now(),
    ip_address inet,
    user_agent text,
    unique (user_id, document_id)
);

create index if not exists idx_user_legal_acceptances_user on public.user_legal_acceptances(user_id);

-- ──────────────────────────────────────────────────────────────────────────────
-- SoundExchange / ASCAP / BMI Royalty Reporting
-- ──────────────────────────────────────────────────────────────────────────────
create table if not exists public.royalty_reports (
    id bigserial primary key,
    report_id uuid not null default gen_random_uuid() unique,
    period_start date not null,
    period_end date not null,
    report_type royalty_report_type not null,
    total_performances bigint not null default 0,
    total_listening_hours numeric(12,2) not null default 0,
    unique_tracks_played int not null default 0,
    unique_listeners int not null default 0,
    gross_revenue_usd numeric(12,2),
    net_royalty_usd numeric(12,2),
    status royalty_report_status not null default 'draft',
    generated_at timestamptz,
    submitted_at timestamptz,
    submitted_by uuid references auth.users(id),
    soundexchange_confirmation text,
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now(),
    unique (period_start, period_end, report_type)
);

create index if not exists idx_royalty_reports_period on public.royalty_reports(period_start, period_end);
create index if not exists idx_royalty_reports_status on public.royalty_reports(status);

-- Track-level performance data for reporting
create table if not exists public.track_performances (
    id bigserial primary key,
    report_id uuid not null references public.royalty_reports(report_id) on delete cascade,
    episode_id uuid,
    track_isrc text,
    track_title text not null,
    track_artist text,
    track_album text,
    performances bigint not null default 0,
    listening_hours numeric(10,2) not null default 0,
    unique_listeners int not null default 0,
    territory_code char(2) not null default 'US',
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now()
);

create index if not exists idx_track_performances_report on public.track_performances(report_id);
create index if not exists idx_track_performances_isrc on public.track_performances(track_isrc);

-- ═════════════════════════════════════════════════════════════════════════════
-- Admin Helper Functions (must be created before RLS policies that reference them)
-- ════════════════════════════════════════════════════════════════════════════

-- Check if user is admin (assumes admin role in users table or custom claim)
create or replace function public.is_admin(user_id uuid)
returns boolean
language sql
security definer
as $$
    select exists (
        select 1 from public.users
        where id = user_id
        and (role = 'admin' or role = 'super_admin')
    )
    or exists (
        select 1 from auth.users
        where id = user_id
        and (raw_user_meta_data->>'role') in ('admin', 'super_admin')
    );
$$;

-- Auto-create moderation queue entry on podcast/episode insert
create or replace function public.enqueue_for_moderation()
returns trigger
language plpgsql
security definer
as $$
declare
    content_type moderation_content_type;
    creator_id uuid;
begin
    if TG_TABLE_NAME = 'podcasts' then
        content_type := 'podcast'::moderation_content_type;
        creator_id := NEW.owner_id;
    elsif TG_TABLE_NAME = 'episodes' then
        content_type := 'episode'::moderation_content_type;
        select owner_id into creator_id from podcasts where id = NEW.podcast_id;
    else
        return NEW;
    end if;

    insert into public.moderation_queue (
        content_type,
        content_id,
        creator_id,
        submission_data,
        status,
        auto_screening_status
    ) values (
        content_type,
        NEW.id,
        creator_id,
        to_jsonb(NEW),
        case
            when NEW.visibility = 'public' then 'pending'::moderation_status
            else 'auto_approved'::moderation_status
        end,
        'pending'::auto_screening_status
    ) on conflict do nothing;

    return NEW;
end $$;

-- ═════════════════════════════════════════════════════════════════════════════
-- RLS Policies
-- ════════════════════════════════════════════════════════════════════════════

-- DMCA Notices: Only admins can view/manage
alter table public.dmca_notices enable row level security;
create policy "Admins can manage DMCA notices" on public.dmca_notices
    for all using (public.is_admin(auth.uid()));

-- Content Reports: Reporters can create, admins can manage, reported creators can view their own
alter table public.content_reports enable row level security;
create policy "Users can create reports" on public.content_reports
    for insert with check (auth.uid() = reporter_id);
create policy "Reporters can view their reports" on public.content_reports
    for select using (auth.uid() = reporter_id);
create policy "Admins can manage all reports" on public.content_reports
    for all using (public.is_admin(auth.uid()));
create policy "Creators can view reports on their content" on public.content_reports
    for select using (
        exists (
            select 1 from public.podcasts p where p."Id" = content_id and p."CreatorId" = auth.uid()
            union
            select 1 from public.episodes e where e."Id" = content_id and e."PodcastId" in (select "Id" from public.podcasts where "CreatorId" = auth.uid())
            union
            select 1 from public.live_audio_rooms r where r."Id" = content_id and r."HostCreatorId" = auth.uid()
        )
    );

-- Creator Applications: Users can create/view own, admins can manage
alter table public.creator_applications enable row level security;
create policy "Users can create application" on public.creator_applications
    for insert with check (auth.uid() = user_id);
create policy "Users can view own application" on public.creator_applications
    for select using (auth.uid() = user_id);
create policy "Users can update own draft application" on public.creator_applications
    for update using (auth.uid() = user_id and status = 'draft');
create policy "Admins can manage applications" on public.creator_applications
    for all using (public.is_admin(auth.uid()));

-- Moderation Queue: Creators can view own submissions, admins manage
alter table public.moderation_queue enable row level security;
create policy "Creators can view own submissions" on public.moderation_queue
    for select using (auth.uid() = creator_id);
create policy "Admins can manage moderation queue" on public.moderation_queue
    for all using (public.is_admin(auth.uid()));

-- Legal Documents: Public read for active, admins manage
alter table public.legal_documents enable row level security;
create policy "Anyone can read active documents" on public.legal_documents
    for select using (is_active = true);
create policy "Admins can manage documents" on public.legal_documents
    for all using (public.is_admin(auth.uid()));

-- User Legal Acceptances: Users manage own, admins view all
alter table public.user_legal_acceptances enable row level security;
create policy "Users can manage own acceptances" on public.user_legal_acceptances
    for all using (auth.uid() = user_id);
create policy "Admins can view all acceptances" on public.user_legal_acceptances
    for select using (public.is_admin(auth.uid()));

-- Royalty Reports: Admins only
alter table public.royalty_reports enable row level security;
create policy "Admins can manage royalty reports" on public.royalty_reports
    for all using (public.is_admin(auth.uid()));

-- Track Performances: Admins only
alter table public.track_performances enable row level security;
create policy "Admins can manage track performances" on public.track_performances
    for all using (public.is_admin(auth.uid()));

-- ══════════════════════════════════════════════════════════════════════════════
-- Updated_at Triggers
-- ═════════════════════════════════════════════════════════════════════════════

create trigger update_dmca_notices_updated_at
    before update on public.dmca_notices
    for each row execute function public.set_updated_at();

create trigger update_content_reports_updated_at
    before update on public.content_reports
    for each row execute function public.set_updated_at();

create trigger update_creator_applications_updated_at
    before update on public.creator_applications
    for each row execute function public.set_updated_at();

create trigger update_moderation_queue_updated_at
    before update on public.moderation_queue
    for each row execute function public.set_updated_at();

create trigger update_legal_documents_updated_at
    before update on public.legal_documents
    for each row execute function public.set_updated_at();

create trigger update_royalty_reports_updated_at
    before update on public.royalty_reports
    for each row execute function public.set_updated_at();

create trigger update_track_performances_updated_at
    before update on public.track_performances
    for each row execute function public.set_updated_at();

-- Trigger for podcasts
drop trigger if exists trigger_enqueue_podcast on public.podcasts;
create trigger trigger_enqueue_podcast
    after insert on public.podcasts
    for each row execute function public.enqueue_for_moderation();

-- Trigger for episodes
drop trigger if exists trigger_enqueue_episode on public.episodes;
create trigger trigger_enqueue_episode
    after insert on public.episodes
    for each row execute function public.enqueue_for_moderation();

-- Trigger for episodes
drop trigger if exists trigger_enqueue_episode on public.episodes;
create trigger trigger_enqueue_episode
    after insert on public.episodes
    for each row execute function public.enqueue_for_moderation();

-- ═════════════════════════════════════════════════════════════════════════════
-- Seed Default Legal Documents
-- ════════════════════════════════════════════════════════════════════════════

insert into public.legal_documents (document_type, version, title, content_md, effective_date, requires_acceptance)
values
    ('creator_agreement', '1.0', 'Creator Agreement',
     '# Creator Agreement\n\n## 1. License Grant\nBy uploading content to EcoCast, you grant us a non-exclusive, worldwide, royalty-free license to host, stream, distribute, and promote your content on the EcoCast platform.\n\n## 2. Content Ownership\nYou retain all ownership rights to your content. You represent that you own or have licensed all rights necessary.\n\n## 3. Content Standards\nYou agree not to upload content that:\n- Infringes intellectual property rights\n- Contains hate speech, harassment, or illegal content\n- Violates applicable laws\n\n## 4. Takedown Compliance\nEcoCast complies with DMCA. We will remove infringing content upon valid notice.\n\n## 5. Termination\nEither party may terminate this agreement. Upon termination, we will remove your content within 30 days.\n\n## 6. Governing Law\nThis agreement is governed by the laws of [Jurisdiction].',
     now(), true),
    ('terms_of_service', '1.0', 'Terms of Service',
     '# Terms of Service\n\n## Acceptance\nBy using EcoCast, you agree to these terms.\n\n## User Conduct\nYou agree not to:\n- Violate laws or regulations\n- Infringe intellectual property\n- Harass or abuse others\n- Attempt unauthorized access\n\n## Content\nUser content is the responsibility of the creator. EcoCast is not liable for user content.\n\n## DMCA\nWe comply with DMCA. See our DMCA Policy for details.\n\n## Termination\nWe may suspend or terminate accounts for violations.\n\n## Disclaimer\nService provided "as is" without warranties.\n\n## Limitation of Liability\nEcoCast not liable for indirect damages.\n\n## Changes\nWe may update these terms. Continued use constitutes acceptance.',
     now(), true),
    ('privacy_policy', '1.0', 'Privacy Policy',
     '# Privacy Policy\n\n## Data We Collect\n- Account information (name, email)\n- Usage data (listening history, preferences)\n- Device information\n\n## How We Use Data\n- Provide and improve service\n- Personalize recommendations\n- Communicate updates\n\n## Data Sharing\n- With service providers (analytics, hosting)\n- For legal compliance\n- Not sold to third parties\n\n## Your Rights\n- Access, correct, delete your data\n- Opt-out of marketing\n- Data portability\n\n## Security\nWe implement reasonable security measures.\n\n## Children\nService not directed to children under 13.\n\n## Contact\nprivacy@ecocast.app',
     now(), true),
    ('dmca_policy', '1.0', 'DMCA Policy',
     '# DMCA Policy\n\n## Designated Agent\nEcoCast Designated Agent\nEmail: dmca@ecocast.app\nAddress: [Company Address]\n\n## Submitting a Notice\nTo file a DMCA notice, provide:\n1. Signature of copyright owner/agent\n2. Identification of copyrighted work\n3. Identification of infringing material\n4. Contact information\n5. Good faith belief statement\n6. Accuracy statement under penalty of perjury\n\n## Counter-Notification\nIf content was removed in error, you may submit a counter-notification with:\n1. Your signature\n2. Identification of removed material\n3. Good faith belief statement\n4. Consent to jurisdiction\n\n## Repeat Infringers\nAccounts with multiple valid takedowns may be terminated.',
     now(), true),
    ('community_guidelines', '1.0', 'Community Guidelines',
     '# Community Guidelines\n\n## Be Respectful\nNo harassment, hate speech, or personal attacks.\n\n## Be Legal\nNo copyright infringement, illegal content, or prohibited activities.\n\n## Be Authentic\nNo impersonation, spam, or deceptive practices.\n\n## Content Standards\n- Mark explicit content appropriately\n- No pornography or sexually explicit material\n- No violence or self-harm promotion\n\n## Enforcement\nViolations may result in content removal, account suspension, or termination.\n\n## Reporting\nReport violations via the in-app reporting tool or email support@ecocast.app.',
     now(), true),
    ('copyright_policy', '1.0', 'Copyright Policy',
     '# Copyright Policy\n\n## Respect Copyright\nOnly upload content you own or have licensed.\n\n## Licensed Music\nIf you include commercial music, you must have:\n- Performance license (ASCAP/BMI/SESAC)\n- Sound recording license (SoundExchange)\n\n## Original Content Encouraged\nWe encourage original content to avoid licensing complexity.\n\n## Automated Screening\nUploads may be screened for copyrighted material.\n\n## Consequences\nUnlicensed commercial music may be muted, blocked, or removed.\n\n## Questions\nContact copyright@ecocast.app for licensing questions.',
     now(), true)
on conflict (document_type, version) do nothing;