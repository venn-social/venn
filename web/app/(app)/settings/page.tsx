import Link from "next/link";
import { redirect } from "next/navigation";
import { LanguagePicker } from "@/components/LanguagePicker";
import { PrivacyToggle } from "@/components/PrivacyToggle";
import { SignOutButton } from "@/components/SignOutButton";
import { fetchProfile } from "@/lib/profile";
import { createClient } from "@/lib/supabase/server";

/**
 * Account settings, porting SettingsView.swift. Just the private-account
 * toggle today, same as iOS — it grows as more settings land.
 */
export default async function SettingsPage() {
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();

  if (!user) {
    redirect("/login");
  }

  const profile = await fetchProfile(supabase, user.id);
  if (!profile) {
    redirect("/onboarding");
  }

  return (
    <main className="w-full mx-auto flex min-h-screen max-w-lg lg:max-w-2xl flex-col gap-4 px-4 py-8">
      <h1 className="text-xl font-semibold text-(--color-text-primary)">Settings</h1>

      <PrivacyToggle userId={user.id} initialIsPrivate={profile.isPrivate} />

      <LanguagePicker userId={user.id} initialLanguage={profile.language} />

      {profile.isPrivate && (
        <Link href="/requests" className="font-semibold text-(--color-accent)">
          Follow requests
        </Link>
      )}

      {/* Last, and visually separated: it is the one control here that
          ends the session rather than adjusting it. */}
      <hr className="mt-4 border-(--color-separator)" />
      <SignOutButton />
    </main>
  );
}
