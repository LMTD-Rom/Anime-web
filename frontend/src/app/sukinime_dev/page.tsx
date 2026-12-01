import { createClient } from "@/lib/supabase/server";
import AdminLogin from "./AdminLogin";
import AdminDenied from "./AdminDenied";
import AdminDashboard from "./AdminDashboard";

export const dynamic = "force-dynamic";

export default async function SukinimeDevPage() {
    const supabase = await createClient();
    const { data: { user } } = await supabase.auth.getUser();

    if (!user) {
        return <AdminLogin />;
    }

    const { data: profile } = await supabase
        .from("profiles")
        .select("is_admin")
        .eq("id", user.id)
        .single();

    if (!profile?.is_admin) {
        return <AdminDenied email={user.email ?? ""} />;
    }

    return <AdminDashboard user={user} />;
}
