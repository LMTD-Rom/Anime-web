"use client";

import { useRouter } from "next/navigation";
import { createClient } from "@/lib/supabase/client";

export default function AdminDenied({ email }: { email: string }) {
    const router = useRouter();
    const supabase = createClient();

    const signOut = async () => {
        await supabase.auth.signOut();
        router.refresh();
    };

    return (
        <div style={{
            minHeight: "100vh",
            display: "flex",
            alignItems: "center",
            justifyContent: "center",
            background: "var(--bg)",
            color: "var(--text)",
            padding: "2rem",
            textAlign: "center",
        }}>
            <div style={{
                background: "var(--surface)",
                padding: "3rem",
                borderRadius: "32px",
                border: "1px solid var(--border)",
                backdropFilter: "blur(20px)",
                maxWidth: "500px",
            }}>
                <div style={{ fontSize: "5rem", marginBottom: "1rem" }}>🚫</div>
                <h1 style={{ fontSize: "1.8rem", fontWeight: 900, marginBottom: "1rem" }}>Access Denied</h1>
                <p style={{ color: "var(--text-muted)", lineHeight: "1.6", marginBottom: "2rem" }}>
                    Maaf bro, akun lu ({email}) terdaftar sebagai user biasa. Dashboard ini cuma buat admin/developer Sukinime aja.
                </p>
                <button onClick={signOut} style={{ background: "var(--accent)", color: "#fff", border: "none", borderRadius: "10px", padding: "0.85rem 1.5rem", fontWeight: 800, cursor: "pointer" }}>Back to Login</button>
            </div>
        </div>
    );
}
