import { redirect } from "next/navigation";

/** The app has no separate marketing page – send visitors to the transactions page (or login). */
export default function Home() {
  redirect("/dashboard");
}
