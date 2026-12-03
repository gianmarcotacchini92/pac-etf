import {createClient} from '@supabase/supabase-js';
// Publishable key, not a service-role secret. RLS and AAL2 enforce authorization.
export const client=createClient('https://uywevgqbcwladgwmwicv.supabase.co',"sb_publishable_WgLZHHCarOXvbYQm6fZHPQ_zwIHB8vY",{auth:{persistSession:false,autoRefreshToken:true,detectSessionInUrl:false,storageKey:'pac.etf.preview.auth'}});
