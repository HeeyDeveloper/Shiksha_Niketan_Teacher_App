import { createClient } from "https://esm.sh/@supabase/supabase-js@2"

const supabaseUrl = Deno.env.get("SUPABASE_URL")!
const supabaseKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!
const db = createClient(supabaseUrl, supabaseKey)

async function runDiagnostics() {
    console.log("--- Reminders Diagnostics ---")

    // 1. Check all students with balance
    const { data: students, error } = await db
        .from('students')
        .select('id, full_name, current_balance, parent_id, parents(parent_name, phone_number)')
        .gt('current_balance', 0)

    if (error) {
        console.error("Error fetching students:", error)
        return
    }

    console.log(`Found ${students?.length || 0} students with balance > 0`)

    for (const s of students || []) {
        console.log(`\nStudent: ${s.full_name}`)
        console.log(`  - Balance: ${s.current_balance}`)
        console.log(`  - parent_id: ${s.parent_id}`)

        const p = s.parents
        if (!p) {
            console.log("  - PARENT DATA MISSING (Join failed or parent_id null)")
        } else {
            console.log(`  - Parent Name: ${p.parent_name}`)
            console.log(`  - Parent Phone: ${p.phone_number}`)
            if (!p.phone_number) {
                console.log("  - PHONE NUMBER MISSING")
            }
        }
    }
}

runDiagnostics()
