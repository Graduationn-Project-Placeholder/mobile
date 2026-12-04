# Live vs. Demo Mode

## Modes
- **Demo Mode (`isFullDemo`)**: Active when `SUPABASE_URL` or `SUPABASE_ANON_KEY` is missing, or when demo mode is forced. Uses local sample fixtures.
- **Hybrid Mode (`isHybridMode`)**: Active when Supabase auth is configured (`authIsLive`) and one or more domain live guards (`*RepositoryTested`) are still `false`. A domain reads live Supabase tables only when its own repository flag is `true`; every other domain stays on sample fixtures. Every flag defaults to `false` until that repository has been tested end to end.
- **Full Live Mode**: Active when `authIsLive` is `true` and all repository live flags are `true`.
