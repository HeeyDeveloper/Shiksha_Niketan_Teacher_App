
import { createClient } from "https://esm.sh/@supabase/supabase-js@2"

const supabaseUrl = "https://advoenboowngwkquoywi.supabase.co"
const supabaseKey = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImFkdm9lbmJvb3duZ3drcXVveXdpIiwicm9sZSI6InNlcnZpY2Vfcm9sZSIsImlhdCI6MTc3MTc4Mjk3MCwiZXhwIjoyMDg3MzU4OTcwfQ.RmVDd914jVL4iM1-OmoSF2l5Uty1aob_6czJcEggVjo"
const db = createClient(supabaseUrl, supabaseKey)

async function diagnose(studentNames: string[]) {
    for (const name of studentNames) {
        console.log(`\n--- Diagnosing: ${name} ---`);
        const { data: student, error } = await db.from('students').select('id, full_name, current_balance').ilike('full_name', `%${name}%`).single();
        if (error || !student) {
            console.error(`Student not found: ${name}`, error);
            continue;
        }

        console.log(`ID: ${student.id}`);
        console.log(`Current Balance: ${student.current_balance}`);

        const { data: invoices } = await db.from('fee_invoices')
            .select('*')
            .eq('student_id', student.id)
            .order('created_at', { ascending: false });

        console.log(`Found ${invoices?.length || 0} invoices:`);
        invoices?.forEach(inv => {
            console.log(`- [${inv.created_at}] Type: ${inv.fee_type}, Total: ${inv.total_amount}, Due: ${inv.due_amount}, Status: ${inv.status}, Remarks: ${inv.remarks}`);
        });

        const unpaid = invoices?.filter(inv => inv.status === 'unpaid').reduce((sum, inv) => sum + Number(inv.due_amount), 0) || 0;
        const partiallyPaid = invoices?.filter(inv => inv.status === 'partially_paid').reduce((sum, inv) => sum + Number(inv.due_amount), 0) || 0;
        
        console.log(`Sum of Unpaid Dues: ${unpaid}`);
        console.log(`Sum of Partially Paid Dues: ${partiallyPaid}`);
        console.log(`Gap (Balance - Unpaid Only): ${student.current_balance - unpaid}`);
        console.log(`Gap (Balance - All Dues): ${student.current_balance - (unpaid + partiallyPaid)}`);
    }
}

diagnose(["Ayush Singh", "Yashu"]);
