export interface User {
  id: number
  display_name: string
  email: string
  avatar: string
  roles: string[]
  is_admin: boolean
  is_staff: boolean
  is_superadmin: boolean
  is_banned: boolean
  current_streak: number
  guild: string | null
  needs_onboarding: boolean
}

export type FlashData = Record<string, string>

export interface Impersonation {
  viewing_as: string | null
  impersonator: string | null
  stop_path: string
}

export interface SharedProps {
  auth: { user: User | null }
  impersonation: Impersonation | null
  flash: FlashData
  sign_in_path: string
  sign_out_path: string
  maintenance_mode: boolean
  reels_enabled: boolean
  guilds_enabled: boolean
  relight_enabled: boolean
  forge_ui_enabled: boolean
  project_creation_closed: boolean
  errors: Record<string, string[]>
  [key: string]: unknown
}

export interface PagyProps {
  count: number
  page: number
  limit: number
  pages: number
  next: number | null
  prev: number | null
}

export type ProjectStatus =
  | 'draft'
  | 'pending'
  | 'approved'
  | 'returned'
  | 'rejected'
  | 'pitch_draft'
  | 'pitch_approved'
  | 'pitch_pending'

export interface ProjectCard {
  id: number
  name: string
  subtitle: string | null
  status: ProjectStatus
  user_display_name: string
  ships_count: number
}

export interface UserAddress {
  address_line1: string | null
  address_line2: string | null
  city: string | null
  state: string | null
  country: string | null
  postal_code: string | null
  phone_number: string | null
}

export interface LinkedProjectSummary {
  id: number
  name: string
}

export interface SubprojectSummary {
  id: number
  name: string
  tier: ProjectTier
  status: ProjectStatus
}

export interface ProjectMember {
  id: number
  display_name: string
  avatar: string
  is_owner: boolean
  collaborator_id: number | null
  hackatime_projects: string[]
}

export interface ProjectPayout {
  hours: number
  logged_hours: number
  coins: number
  streak_multiplier: number | null
  guild_multiplier: number | null
  team_total: number | null
}

export interface ProjectDetail {
  id: number
  name: string
  subtitle: string | null
  tags: string[]
  repo_link: string | null
  journal_branch: string | null
  journal_parse_failed: boolean
  status: ProjectStatus
  devlog_mode: 'website' | 'git' | null
  review_feedback: string | null
  uses_ai: boolean
  ai_usage: string | null
  hackatime_projects?: string[]
  tier: ProjectTier
  coin_rate: number
  payout: ProjectPayout | null
  stowed_subproject_coins: { coins: number; count: number } | null
  from_slack: boolean
  macondo_import: MacondoImport | null
  cover_image_url: string | null
  built_at: string | null
  build_proof_url: string | null
  build_review: boolean
  fabricate_transfer: { url: string; stage: 'build' | 'design' } | null
  fabricate_transfer_stage: 'build' | 'design' | null
  linked_project: LinkedProjectSummary | null
  parent_project: (LinkedProjectSummary & { coin_rate: number; approved: boolean }) | null
  subprojects: SubprojectSummary[]
  airtable_sent: boolean
  hca_address_portal_url: string
  user_id: number
  user_display_name: string
  user_avatar: string
  members: ProjectMember[]
  max_team_size: number
  user_has_address: boolean
  user_idv_verified: boolean
  user_verification_status: string | null
  user_address: UserAddress | null
  created_at: string
}

export type ProjectTier = 'tier_1' | 'tier_2' | 'tier_3' | 'tier_4' | 'tier_build_review'

export interface MacondoImport {
  url: string
  tier: number | null
  confirmed: boolean
  selectable_tiers: ProjectTier[]
}

export interface ProjectForm {
  id?: number
  name: string
  subtitle: string
  repo_link: string
  tags: string[]
  tier: ProjectTier
  devlog_mode?: string | null
  build_review?: boolean
  linked_project_id?: number | null
  parent_project_id?: number | null
  uses_ai: boolean
  ai_usage: string
  hackatime_projects?: string[]
}

export interface HackatimeProject {
  name: string
  seconds: number
  languages: string[]
  repo: string | null
  last_heartbeat: string | null
}

export interface AdminUserRow {
  id: number
  display_name: string
  email: string
  roles: string[]
  projects_count: number
  is_banned: boolean
  is_discarded: boolean
  created_at: string
}

export interface AdminUserDetail {
  id: number
  display_name: string
  email: string
  avatar: string
  roles: string[]
  permissions: string[]
  timezone: string
  is_banned: boolean
  ban_reason: string | null
  shop_unlocked: boolean
  maintenance_bypass: boolean
  nda_bypass: boolean
  verification_status: string | null
  bypass_idv: boolean
  idv_verified: boolean
  referral_code: string | null
  fulfillment_regions: string[]
  is_discarded: boolean
  discarded_at: string | null
  created_at: string
  current_streak: number
  longest_streak: number
  streak_freezes: number
  guild: string | null
}

export interface HackatimeInfo {
  username: string
  trust_level: string
  suspected: boolean
  banned: boolean
  total_coding_time: number | null
  days_active: number | null
  last_heartbeat_at: string | null
}

export interface UserNote {
  id: number
  content: string
  author_name: string
  author_avatar: string
  created_at: string
}

export interface ProjectNote {
  id: number
  content: string
  author_name: string
  author_avatar: string
  created_at: string
}

export interface KudoEntry {
  id: number
  content: string
  author_name: string
  author_avatar: string
  created_at: string
}

export interface AdminProjectRow {
  id: number
  name: string
  status: ProjectStatus
  user_id: number
  user_display_name: string
  ships_count: number
  is_discarded: boolean
  created_at: string
}

export interface AdminDevlog {
  id: number
  title: string
  content: string
  time_spent: string | null
  time_hours: number | null
  lapse_urls: string[]
  created_at: string
  meets_requirements: boolean
  content_lost: boolean
  validation: {
    content_length: number
    min_content_length: number
    has_image: boolean
    meets_length_requirement: boolean
    meets_image_requirement: boolean
  }
}

export interface AdminProjectDetail {
  id: number
  name: string
  subtitle: string | null
  description: string | null
  red_flags: string[]
  green_flags: string[]
  repo_link: string | null
  tags: string[]
  status: ProjectStatus
  review_feedback: string | null
  reviewed_at: string | null
  reviewer_display_name: string | null
  pitch_text: string | null
  from_slack: boolean
  slack_url: string | null
  tier: ProjectTier
  budget: string | null
  cover_image_url: string | null
  override_hours: number | null
  override_hours_justification: string | null
  readme_cache: string | null
  readme_fetched_at: string | null
  total_hours: number
  devlog_hours: number
  devlogs: AdminDevlog[]
  notes: ProjectNote[]
  hidden: boolean
  shadow_banned: boolean
  staff_pick: boolean
  built_at: string | null
  build_proof_url: string | null
  build_review: boolean
  linked_project: LinkedProjectSummary | null
  parent_project: SubprojectSummary | null
  subprojects: SubprojectSummary[]
  is_discarded: boolean
  discarded_at: string | null
  user_id: number
  user_display_name: string
  user_email: string
  user_has_address: boolean
  members: { user_id: number; display_name: string; avatar: string; is_owner: boolean }[]
  payouts: {
    user_id: number
    display_name: string
    hours: number
    coins: number
    streak_multiplier: number | null
    guild_multiplier: number | null
  }[]
  created_at: string
}

export interface SubmissionRequirement {
  key: string
  label: string
  ok: boolean | null
  detail: string | null
}

export type SupportTicketStatus = 'open' | 'claimed' | 'resolved'

export interface AdminSupportTicketRow {
  id: number
  slack_display_name: string
  slack_avatar_url: string | null
  original_text: string
  status: SupportTicketStatus
  claimed_by_name: string | null
  resolved_by_name: string | null
  slack_thread_url: string
  bts_thread_url: string | null
  created_at: string
  resolved_at: string | null
}

export interface SupportLeaderboardEntry {
  name: string
  count: number
}

export interface SupportThreadMessage {
  text: string
  user: string
  display_name: string
  avatar_url: string | null
  ts: string
  is_bot: boolean
  created_at: string
}
