# Supabase Integration Setup Guide

This guide explains how to configure Supabase integration for the EcoWatt/SmartGov application.

## Manual Configuration Required

### 1. Environment Variables (.env file)

You need to add your Supabase project credentials to the `.env` file in the project root:

```
# Supabase Configuration
SUPABASE_URL=your_supabase_project_url_here
SUPABASE_ANON_KEY=your_supabase_anon_key_here
```

**Where to find these values:**
1. Go to [Supabase](https://supabase.com/) and create a project (or use existing one)
2. In your project dashboard, go to Settings → API
3. Copy the "Project URL" to `SUPABASE_URL`
4. Copy the "anon public" key to `SUPABASE_ANON_KEY`

### 2. Database Setup

After connecting Supabase, you'll need to set up your database tables. The application expects certain tables for different features.

#### Essential Tables to Create:

You can create these tables using the Supabase SQL editor:

```sql
-- User profiles (extends Supabase auth.users)
create table public.profiles (
  id uuid references auth.users on delete cascade primary key,
  full_name text,
  avatar_url text,
  website text,
  updated_at timestamp with time zone,
  created_at timestamp with time zone default now()
);

-- Row Level Security for profiles
alter table public.profiles enable row level security;

create policy "Public profiles are viewable by everyone"
  on public.profiles for select
  using ( true );

create policy "Users can insert their own profile"
  on public.profiles for insert
  with check ( auth.uid() = id );

create policy "Users can update own profile"
  on public.profiles for update
  using ( auth.uid() = id );

-- Telemetry data table (example)
create table public.telemetry_data (
  id uuid default uuid_generate_v4() primary key,
  user_id uuid references auth.users not null,
  energy_consumption decimal,
  timestamp timestamp with time zone default now(),
  metadata jsonb default '{}'::jsonb
);

alter table public.telemetry_data enable row level security;

create policy "Users can view their own telemetry data"
  on public.telemetry_data for select
  using ( auth.uid() = user_id );

create policy "Users can insert their own telemetry data"
  on public.telemetry_data for insert
  with check ( auth.uid() = user_id );

-- Whistleblowing reports table
create table public.whistleblowing_reports (
  id uuid default uuid_generate_v4() primary key,
  user_id uuid references auth.users,
  title text not null,
  description text,
  category text,
  status text default 'pending',
  created_at timestamp with time zone default now(),
  updated_at timestamp with time zone default now()
);

alter table public.whistleblowing_reports enable row level security;

-- Ethics cases table
create table public.ethics_cases (
  id uuid default uuid_generate_v4() primary key,
  user_id uuid references auth.users,
  case_number text unique,
  title text not null,
  description text,
  status text default 'open',
  priority text default 'medium',
  created_at timestamp with time zone default now(),
  updated_at timestamp with time zone default now()
);

alter table public.ethics_cases enable row level security;

-- Alerts/notifications table
create table public.alerts (
  id uuid default uuid_generate_v4() primary key,
  user_id uuid references auth.users,
  title text not null,
  message text,
  alert_type text,
  is_read boolean default false,
  created_at timestamp with time zone default now()
);

alter table public.alerts enable row level security;

create policy "Users can view their own alerts"
  on public.alerts for select
  using ( auth.uid() = user_id );

create policy "Users can insert their own alerts"
  on public.alerts for insert
  with check ( auth.uid() = user_id );

create policy "Users can update own alerts"
  on public.alerts for update
  using ( auth.uid() = user_id );
```

### 3. Storage Setup (Optional)

If you plan to store file uploads (avatars, documents, etc.), you'll need to set up storage buckets:

1. In Supabase dashboard, go to Storage
2. Create buckets for:
   - `avatars` (for user profile images)
   - `documents` (for uploaded files)
   - `evidence` (for whistleblowing evidence, etc.)

Configure appropriate security policies for each bucket.

## Using the Supabase Services

### Supabase Authentication Service

The application now includes a `SupabaseAuthService` that you can use instead of or alongside the existing `AuthService`.

To use it in your code:
```dart
final supabaseAuth = ref.read(supabaseAuthServiceProvider);

// Sign in
final response = await supabaseAuth.signInWithEmailPassword(
  email: 'user@example.com',
  password: 'securepassword',
);

// Check if authenticated
final isAuthenticated = supabaseAuth.isAuthenticated();

// Get current user
final user = supabaseAuth.getCurrentUser();

// Sign out
await supabaseAuth.signOut();
```

### Supabase Database Service

For general database operations, use the `SupabaseService`:
```dart
final supabase = ref.read(supabaseServiceProvider);

// Insert data
final result = await supabase.insertIntoTable('telemetry_data', {
  'user_id': user.id,
  'energy_consumption': 125.5,
});

// Get data
final telemetryData = await supabase.getFromTable(
  'telemetry_data',
  queryParams: {
    'user_id': user.id,
  }
);

// Listen to real-time updates
final subscription = supabase.listenToTable('telemetry_data').listen((data) {
  // Handle real-time updates
});

// Don't forget to cancel subscription when done
// await subscription.cancel();
```

## Migration Notes

If you want to migrate from the existing custom auth system to Supabase auth:

1. Update `main.dart` to use Supabase initialization (already done)
2. Replace calls to `AuthService` with `SupabaseAuthService` where appropriate
3. Migrate existing user data to Supabase auth.users table
4. Update any custom token storage logic to use Supabase sessions

## Security Considerations

1. **Row Level Security (RLS)**: Make sure to enable RLS on all tables and create appropriate policies
2. **API Keys**: Never expose your `service_role` key in the client app - only use the `anon`/`publishable` key
3. **Environment Variables**: Keep your `.env` file secure and never commit it to version control
4. **Validation**: Always validate and sanitize data on both client and server sides

## Troubleshooting

1. **Initialization errors**: Double-check your SUPABASE_URL and SUPABASE_ANON_KEY values
2. **CORS issues**: Make sure your Supabase project allows requests from your app's domain
3. **Auth errors**: Verify that email/password authentication is enabled in Supabase Auth settings
4. **Database errors**: Check that RLS policies are correctly configured and not blocking legitimate requests

For more information, visit the [Supabase Flutter documentation](https://supabase.com/docs/guides/flutter).