// @ts-expect-error Deno module import
import { createClient } from "https://esm.sh/@supabase/supabase-js@2"

// Declare Deno to fix TypeScript linting in non-Deno environments
declare const Deno: any;
const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Content-Type': 'application/json',
}


// ─── Meta WhatsApp Cloud API helper ──────────────────────────────────────────
async function sendWhatsAppTemplate(
  phoneNumberId: string,
  accessToken: string,
  to: string,  // full E.164 format, e.g. "919876543210"
  templateName: string,
  components: object[],
  languageCode: string = "en"
): Promise<{ ok: boolean; data: any }> {
  const url = `https://graph.facebook.com/v19.0/${phoneNumberId}/messages`
  // Sanitize components: replace newlines/tabs in text parameters (Meta Error #132018)
  const sanitizedComponents = components.map((comp: any) => ({
    ...comp,
    parameters: comp.parameters?.map((p: any) =>
      p.type === "text" ? { ...p, text: p.text.replace(/[\n\t]/g, " ").replace(/\s{5,}/g, "    ") } : p
    )
  }))

  const body = {
    messaging_product: "whatsapp",
    to,
    type: "template",
    template: {
      name: templateName,
      language: { code: languageCode },
      components: sanitizedComponents,
    },
  }
  const res = await fetch(url, {
    method: "POST",
    headers: {
      Authorization: `Bearer ${accessToken}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify(body),
  })
  const data = await res.json()
  return { ok: res.ok, data }
}

async function sendWhatsAppDocument(
  phoneNumberId: string,
  accessToken: string,
  to: string,
  documentUrl: string,
  fileName: string
): Promise<void> {
  const url = `https://graph.facebook.com/v19.0/${phoneNumberId}/messages`
  const res = await fetch(url, {
    method: "POST",
    headers: {
      Authorization: `Bearer ${accessToken}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      messaging_product: "whatsapp",
      to,
      type: "document",
      document: {
        link: documentUrl,
        filename: fileName,
      },
    }),
  })

  if (!res.ok) {
    const data = await res.json()
    console.warn("[WA] Document Meta Error:", data)
  }
}

// ─── Phone formatter (Robust Indian E.164) ───────────────────────────────────
function formatPhone(raw: string): string {
  if (!raw) return "";
  // 1. Remove all non-digits
  let digits = raw.replace(/\D/g, "");

  // 2. Clear leading zeros (common in local dialling)
  while (digits.startsWith("0")) {
    digits = digits.substring(1);
  }

  // 3. Handle double-prefixed numbers (e.g. 919198...)
  if (digits.length > 12 && digits.startsWith("9191")) {
    digits = digits.substring(2);
  }

  // 4. If it's 10 digits, it's a local Indian number, add 91
  if (digits.length === 10) {
    return "91" + digits;
  }

  // 5. If it's already 12 digits starting with 91, return as is
  if (digits.length === 12 && digits.startsWith("91")) {
    return digits;
  }

  // 6. Generic E.164 fallback
  return digits;
}

// ─── Main handler ─────────────────────────────────────────────────────────────
Deno.serve(async (req: any) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders })

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL")!
    const supabaseKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!
    const phoneNumberId = Deno.env.get("WA_PHONE_NUMBER_ID")
    const accessToken = Deno.env.get("WA_ACCESS_TOKEN")

    const db = createClient(supabaseUrl, supabaseKey)

    let body: any
    try {
      body = await req.json()
      console.log(`[WA] Incoming Request Action: ${body.action}`, body)
    } catch {
      throw new Error("Invalid JSON body")
    }

    const { action } = body;
    // Normalize body: If data is wrapped in a 'data' field (resilience layer), flatten it
    if (body.data) {
      body = { ...body, ...body.data };
    }

    // Determine target phone (Resilience: try multiple fields)
    let targetPhone = formatPhone(body.to_phone || body.phone || body.to || "");
    const requestLanguage = body.languageCode || "en";

    // ─── Standard Action Handlers ──────────────────────────────────────────────

    // 1. Fee Payment Received (Admin Manual)
    if (action === "fee_payment_received") {
      const { student_id, amount_paid, remaining_balance, payment_id, pdf_url } = body;

      // 1. Resolve Target Phone
      if (!targetPhone && student_id) {
        const { data: student } = await db.from("students").select("parents(phone_number)").eq("id", student_id).single();
        const rawParent = (student as any)?.parents;
        const parent = Array.isArray(rawParent) ? rawParent[0] : rawParent;
        if (parent?.phone_number) targetPhone = formatPhone(parent.phone_number);
      }

      // 2. Resolve Parent Name
      const { data: studentData } = await db.from("students").select("full_name, parents(parent_name)").eq("id", student_id).single();
      const parentName = Array.isArray((studentData as any)?.parents) ? (studentData as any)?.parents[0]?.parent_name : (studentData as any)?.parents?.parent_name;

      if (!targetPhone) throw new Error("Target phone not found for fee_payment_received");

      console.log(`[WA] Preparing fee_payment_received for ${targetPhone}...`);

      const components: any[] = [];

      // 3. Add Header (Priority 1) - Restoring filename to ensure it opens correctly
      if (pdf_url && pdf_url.trim() !== "") {
        console.log(`[WA] Attaching DOCUMENT header: ${pdf_url}`);
        components.push({
          type: "header",
          parameters: [{ type: "document", document: { link: pdf_url, filename: "Receipt.pdf" } }]
        });
      }

      // 4. Add Body (Priority 2)
      components.push({
        type: "body",
        parameters: [
          { type: "text", text: parentName || "Parent" },
          { type: "text", text: String(amount_paid) },
          { type: "text", text: String(remaining_balance) },
        ]
      });

      console.log(`[WA] Final Components:`, JSON.stringify(components));

      const res = await sendWhatsAppTemplate(phoneNumberId, accessToken, targetPhone, "fee_payment_received", components, requestLanguage);
      console.log(`[WA] Meta Response for ${targetPhone}:`, res);



      if (payment_id) {
        await db.from("fee_payments").update({
          whatsapp_status: res.ok ? 'sent' : 'failed',
          whatsapp_message_id: res.data?.messages?.[0]?.id,
          whatsapp_error: res.ok ? null : JSON.stringify(res.data)
        }).eq("id", payment_id);
      }

      return new Response(JSON.stringify({
        success: res.ok,
        targetPhone,
        metaResponse: res.data,
        debug_components: components // Reveal what was actually sent
      }), { headers: corsHeaders, status: res.ok ? 200 : 400 });

    }

    if (action === "new_fee_charge_alert") {
      const { student_id, purpose, month, amount, balance, pdf_url, header_text } = body;

      if (!targetPhone && student_id) {
        const { data: student } = await db.from("students").select("parents(phone_number)").eq("id", student_id).single();
        const rawParent = (student as any)?.parents;
        const parent = Array.isArray(rawParent) ? rawParent[0] : rawParent;
        if (parent?.phone_number) targetPhone = formatPhone(parent.phone_number);
      }

      const { data: student } = await db.from("students").select("full_name, parents(parent_name)").eq("id", student_id).single();
      const parentName = Array.isArray((student as any)?.parents) ? (student as any)?.parents[0]?.parent_name : (student as any)?.parents?.parent_name;

      if (!targetPhone) throw new Error("Target phone not found for new_fee_charge_alert");

      console.log(`[WA] Sending new_fee_charge_alert to ${targetPhone}...`);
      const components: any[] = [
        {
          type: "body", parameters: [
            { type: "text", text: parentName || "Parent" },
            { type: "text", text: student.full_name },
            { type: "text", text: String(purpose) },
            { type: "text", text: String(month) },
            { type: "text", text: String(amount) },
            { type: "text", text: String(balance) },
          ]
        },
      ];

      // new_fee_charge_alert template alignment: 
      // If pdf_url is provided, use it. Otherwise, use a text header as fallback if the template supports it,
      // or if Meta expects a header but none is sent, it will error (#132012).
      if (pdf_url) {
        components.unshift({
          type: "header",
          parameters: [{ type: "document", document: { link: pdf_url, filename: "Notification.pdf" } }]
        });
      } else if (header_text) {
        components.unshift({
          type: "header",
          parameters: [{ type: "text", text: String(header_text) }]
        });
      }

      const res = await sendWhatsAppTemplate(phoneNumberId, accessToken, targetPhone, "new_fee_charge_alert", components, requestLanguage);
      console.log(`[WA] Meta Response for ${targetPhone}:`, res);

      return new Response(JSON.stringify({ success: res.ok, ...res.data }), { headers: corsHeaders, status: res.ok ? 200 : 400 });
    }

    if (action === "fee_due_reminder" || action === "fee_statement" || action === "fee_statement_notification") {
      const { student_id, due_amount, month_label, total_billed, total_paid, net_balance, month } = body;

      if (!targetPhone && student_id) {
        const { data: student } = await db.from("students").select("parents(phone_number)").eq("id", student_id).single();
        const rawParent = (student as any)?.parents;
        const parent = Array.isArray(rawParent) ? rawParent[0] : rawParent;
        if (parent?.phone_number) targetPhone = formatPhone(parent.phone_number);
      }

      if (!targetPhone) throw new Error("Target phone not found for reminder");

      const { data: studentData } = await db.from("students").select("full_name, parents(parent_name)").eq("id", student_id).single();
      const parentName = Array.isArray((studentData as any)?.parents) ? (studentData as any)?.parents[0]?.parent_name : (studentData as any)?.parents?.parent_name;

      console.log(`[WA] Sending ${action} to ${targetPhone}...`);

      // Determine which template to use
      const templateName = (action === "fee_statement" || action === "fee_statement_notification") ? "fee_statement_notification" : "fee_due_reminder";

      let components: any[] = [];
      if (templateName === "fee_statement_notification") {
        const studentName = studentData?.full_name || "Student";
        const feeMonth = String(month || month_label || "Current Month");
        const billed = String(total_billed || due_amount || "0");
        const paid = String(total_paid || "0");
        const balance = String(net_balance || due_amount || "0");
        const { pdf_url } = body;

        const bodyText = `Account summary for ${studentName} (${feeMonth}):\n` +
          `• Total Billed: ₹${billed}\n` +
          `• Total Paid: ₹${paid}\n` +
          `• Balance: ₹${balance}`;

        components = [
          {
            type: "body", parameters: [
              { type: "text", text: parentName || "Parent" },
              { type: "text", text: bodyText },
            ]
          },
        ];

        if (pdf_url) {
          components.unshift({
            type: "header",
            parameters: [{ type: "document", document: { link: pdf_url, filename: "Statement.pdf" } }]
          });
        }
      } else {
        const { pdf_url, header_text } = body;
        components = [
          {
            type: "body", parameters: [
              { type: "text", text: parentName || "Parent" },
              { type: "text", text: String(due_amount) },
              { type: "text", text: String(month_label || month) },
            ]
          },
        ];

        // fee_due_reminder template in Meta has a DOCUMENT header — only attach when a real PDF URL is present.
        // NEVER send a TEXT header for fee_due_reminder: Meta will return error 132012.
        if (pdf_url && pdf_url.trim() !== "") {
          const filename = templateName.includes("reminder") ? "Student Fee Dues Receipt.pdf" : (templateName.includes("statement") ? "Statement.pdf" : "Invoice.pdf");
          components.unshift({
            type: "header",
            parameters: [{ type: "document", document: { link: pdf_url, filename } }]
          });
        }
      }

      const res = await sendWhatsAppTemplate(phoneNumberId, accessToken, targetPhone, templateName, components, requestLanguage);
      console.log(`[WA] Meta Response for ${targetPhone}:`, res);



      return new Response(JSON.stringify({ success: res.ok, ...res.data }), { headers: corsHeaders, status: res.ok ? 200 : 400 });
    }

    if (action === "salary_approved") {
      const { staff_id, month, amount } = body;

      if (!targetPhone && staff_id) {
        const { data: profile } = await db.from("profiles").select("phone").eq("id", staff_id).single();
        if (profile?.phone) targetPhone = formatPhone(profile.phone);
      }

      const { data: profile } = await db.from("profiles").select("full_name").eq("id", staff_id).single();

      if (!targetPhone) throw new Error("Staff phone not found");

      console.log(`[WA] Sending salary_approved to ${targetPhone}...`);
      const { pdf_url: salaryPdfUrl } = body;
      const salaryComponents: any[] = [];
      if (salaryPdfUrl && salaryPdfUrl.trim() !== "") {
        salaryComponents.push({
          type: "header",
          parameters: [{ type: "document", document: { link: salaryPdfUrl, filename: "Salary_Slip.pdf" } }]
        });
      }
      salaryComponents.push({
        type: "body", parameters: [
          { type: "text", text: profile.full_name },
          { type: "text", text: String(month) },
          { type: "text", text: String(amount) },
        ]
      });
      let res = await sendWhatsAppTemplate(phoneNumberId, accessToken, targetPhone, "salary_approved", salaryComponents, requestLanguage);
      console.log(`[WA] Meta Response for ${targetPhone}:`, res);

      // Fallback if template is missing in Meta
      if (!res.ok && (res.data?.error?.code === 132001 || res.data?.error?.message?.includes("does not exist"))) {
        console.warn(`[WA] salary_approved template missing, falling back to system_alert_notification...`);
        const fallbackMsg = `Hello ${profile.full_name}, your salary slip for ${month} has been generated. Net Pay: ₹${amount}. Please check the staff portal for details.`;
        res = await sendWhatsAppTemplate(phoneNumberId, accessToken, targetPhone, "system_alert_notification", [
          {
            type: "body", parameters: [
              { type: "text", text: fallbackMsg },
            ]
          },
        ], requestLanguage);
        console.log(`[WA] Fallback Meta Response for ${targetPhone}:`, res);
      }


      return new Response(JSON.stringify({ success: res.ok, ...res.data }), { headers: corsHeaders, status: res.ok ? 200 : 400 });
    }

    if (action === "leave_approval_notification") {
      const { staff_id, from_date, to_date, status: leaveStatus } = body;

      if (!targetPhone && staff_id) {
        const { data: profile } = await db.from("profiles").select("phone").eq("id", staff_id).single();
        if (profile?.phone) targetPhone = formatPhone(profile.phone);
      }
      const { data: profile } = await db.from("profiles").select("full_name").eq("id", staff_id).single();

      if (!targetPhone) throw new Error("Staff phone not found");

      // Template variables: {{1}} Staff Name, {{2}} From, {{3}} To, {{4}} Status (Approved/Rejected)
      let res = await sendWhatsAppTemplate(phoneNumberId, accessToken, targetPhone, "leave_approval_notification", [
        {
          type: "body", parameters: [
            { type: "text", text: profile.full_name },
            { type: "text", text: String(from_date) },
            { type: "text", text: String(to_date) },
            { type: "text", text: String(leaveStatus) },
          ]
        },
      ], requestLanguage);

      console.log(`[WA] Leave Notification Result for ${targetPhone}:`, res);

      // Fallback if template is missing or fails (Meta Error #132001 or general failure)
      if (!res.ok) {
        console.warn(`[WA] leave_approval_notification failed, falling back to system_alert_notification...`, res.data);
        const fallbackMsg = `Hello ${profile.full_name}, your leave request from ${from_date} to ${to_date} has been ${leaveStatus}. Please check the staff app for details.`;
        res = await sendWhatsAppTemplate(phoneNumberId, accessToken, targetPhone, "system_alert_notification", [
          {
            type: "body", parameters: [
              { type: "text", text: fallbackMsg },
            ]
          },
        ], requestLanguage);
        console.log(`[WA] Leave Fallback Result for ${targetPhone}:`, res);
      }



      return new Response(JSON.stringify({ success: res.ok, ...res.data }), { headers: corsHeaders, status: res.ok ? 200 : 400 });
    }

    if (action === "system_parent_announcement") {
      const { school_name, header_text, message, pdf_url, image_url } = body;

      if (!targetPhone) throw new Error("Target phone number missing for announcement.");

      // Template variables: {{1}} Header, {{2}} Message body, {{3}} Footer (School Name)
      const components: any[] = [
        {
          type: "body", parameters: [
            { type: "text", text: String(header_text) },
            { type: "text", text: String(message) },
            { type: "text", text: String(school_name) },
          ]
        },
      ];

      if (pdf_url) {
        components.unshift({
          type: "header",
          parameters: [{ type: "document", document: { link: pdf_url, filename: "Announcement.pdf" } }]
        });
      } else if (image_url) {
        components.unshift({
          type: "header",
          parameters: [{ type: "image", image: { link: image_url } }]
        });
      }

      const res = await sendWhatsAppTemplate(phoneNumberId, accessToken, targetPhone, "system_parent_announcement", components, requestLanguage);

      return new Response(JSON.stringify({ success: res.ok, ...res.data }), { headers: corsHeaders, status: res.ok ? 200 : 400 });
    }

    if (action === "system_alert_notification_parent") {
      const { closure_date, reason, resume_date, pdf_url } = body;

      if (!targetPhone) throw new Error("Target phone number missing for closure alert.");

      // Template variables: {{1}} Closure Date, {{2}} Reason, {{3}} Resumption Date
      const components: any[] = [
        {
          type: "body", parameters: [
            { type: "text", text: String(closure_date) },
            { type: "text", text: String(reason) },
            { type: "text", text: String(resume_date) },
          ]
        },
      ];

      if (pdf_url) {
        components.unshift({
          type: "header",
          parameters: [{ type: "document", document: { link: pdf_url, filename: "Circular.pdf" } }]
        });
      }

      const res = await sendWhatsAppTemplate(phoneNumberId, accessToken, targetPhone, "system_alert_notification_parent", components, requestLanguage);



      return new Response(JSON.stringify({ success: res.ok, ...res.data }), { headers: corsHeaders, status: res.ok ? 200 : 400 });
    }

    if (action === "enrollment_update") {
      const { student_id, admission_no, class_name, academic_year, enrollment_date } = body;

      if (!targetPhone && student_id) {
        const { data: student } = await db.from("students").select("parents(phone_number)").eq("id", student_id).single();
        const rawParent = (student as any)?.parents;
        const parent = Array.isArray(rawParent) ? rawParent[0] : rawParent;
        if (parent?.phone_number) targetPhone = formatPhone(parent.phone_number);
      }

      const { data: student } = await db.from("students").select("full_name, parents(parent_name)").eq("id", student_id).single();
      const parentName = Array.isArray((student as any)?.parents) ? (student as any)?.parents[0]?.parent_name : (student as any)?.parents?.parent_name;

      if (!targetPhone) throw new Error("Target phone not found for enrollment_update");

      // Template variables: {{1}} Parent, {{2}} Student, {{3}} Admission No, {{4}} Class, {{5}} Year, {{6}} Date
      const res = await sendWhatsAppTemplate(phoneNumberId, accessToken, targetPhone, "enrollment_update", [
        {
          type: "body", parameters: [
            { type: "text", text: parentName || "Parent" },
            { type: "text", text: student.full_name },
            { type: "text", text: String(admission_no) },
            { type: "text", text: String(class_name) },
            { type: "text", text: String(academic_year) },
            { type: "text", text: String(enrollment_date) },
          ]
        },
      ], requestLanguage);



      return new Response(JSON.stringify({ success: res.ok, ...res.data }), { headers: corsHeaders, status: res.ok ? 200 : 400 });
    }

    if (action === "student_promotion_alert") {
      // Template variables: {{1}} Student Name, {{2}} Academic Year, {{3}} Class, {{4}} Fee Details, {{5}} Total Amount
      const { student_id, student_name, academic_year, class_name, fee_details, total_amount } = body;

      if (!targetPhone && student_id) {
        const { data: student } = await db.from("students").select("parents(phone_number)").eq("id", student_id).single();
        const rawParent = (student as any)?.parents;
        const parent = Array.isArray(rawParent) ? rawParent[0] : rawParent;
        if (parent?.phone_number) targetPhone = formatPhone(parent.phone_number);
      }

      if (!targetPhone) throw new Error("Target phone not found for student_promotion_alert");

      const res = await sendWhatsAppTemplate(phoneNumberId, accessToken, targetPhone, "student_promotion_alert", [
        {
          type: "body", parameters: [
            { type: "text", text: String(student_name) },
            { type: "text", text: String(academic_year) },
            { type: "text", text: String(class_name) },
            { type: "text", text: String(fee_details || "New session charges will be applied.") },
            { type: "text", text: String(total_amount || "0") },
          ]
        },
      ], requestLanguage);

      console.log(`[WA] Promotion Alert Result for ${targetPhone}:`, res);
      return new Response(JSON.stringify({ success: res.ok, ...res.data }), { headers: corsHeaders, status: res.ok ? 200 : 400 });
    }

    if (action === "system_alert_notification" || action === "staff_broadcast" || action === "system_alert") {
      const { message, student_id, pdf_url, image_url, header_text } = body;

      // Self-Healing: If phone is missing but student_id is present, look it up!
      if (!targetPhone && student_id) {
        console.log(`[WA] Phone missing for student_id: ${student_id}, attempting auto-lookup...`);
        const { data: student } = await db.from("students").select("parents(phone_number)").eq("id", student_id).single();
        const rawParent = (student as any)?.parents;
        const parent = Array.isArray(rawParent) ? rawParent[0] : rawParent;

        if (parent?.phone_number) {
          targetPhone = formatPhone(parent.phone_number);
          console.log(`[WA] Auto-lookup success: ${targetPhone}`);
        }
      }

      if (!targetPhone) throw new Error("Target phone number missing and could not be resolved.");

      // Template variables: {{1}} Message
      const components: any[] = [
        {
          type: "body", parameters: [
            { type: "text", text: String(message) },
          ]
        },
      ];

      if (pdf_url) {
        const docFilename = action === "staff_broadcast" ? "Broadcast.pdf" : "Document.pdf";
        components.unshift({
          type: "header",
          parameters: [{ type: "document", document: { link: pdf_url, filename: docFilename } }]
        });
      } else if (image_url) {
        components.unshift({
          type: "header",
          parameters: [{ type: "image", image: { link: image_url } }]
        });
      } else if (header_text) {
        // Fallback for text headers for generic alerts
        components.unshift({
          type: "header",
          parameters: [{ type: "text", text: String(header_text) }]
        });
      }

      const res = await sendWhatsAppTemplate(phoneNumberId, accessToken, targetPhone, "system_alert_notification", components, requestLanguage);



      return new Response(JSON.stringify({ success: res.ok, ...res.data }), { headers: corsHeaders, status: res.ok ? 200 : 400 });
    }



    // Default Fallback

    console.log(`[WA] Unknown action: ${action}, using generic alert fallback.`);
    const { student_id } = body;
    const fallbackMsg = body.message || "New notification from School.";

    // Self-Healing Fallback: Lookup phone if missing
    if (!targetPhone && student_id) {
      console.log(`[WA] Fallback phone missing for student_id: ${student_id}, attempting lookup...`);
      const { data: student } = await db.from("students").select("parents(phone_number)").eq("id", student_id).single();
      const rawParent = (student as any)?.parents;
      const parent = Array.isArray(rawParent) ? rawParent[0] : rawParent;
      if (parent?.phone_number) targetPhone = formatPhone(parent.phone_number);
    }

    if (targetPhone) {
      console.log(`[WA] Sending system_alert to ${targetPhone}...`);
      const res = await sendWhatsAppTemplate(phoneNumberId, accessToken, targetPhone, "system_alert_notification", [
        {
          type: "body", parameters: [
            { type: "text", text: String(fallbackMsg) },
          ]
        },
      ], requestLanguage);
      console.log(`[WA] Meta Response (fallback) for ${targetPhone}:`, res);



      return new Response(JSON.stringify({
        success: res.ok,
        delivered_to: targetPhone,
        meta_response: res.data
      }), { headers: corsHeaders, status: res.ok ? 200 : 400 });
    }

    throw new Error(`Unknown action and no target phone: ${action}`);
  } catch (err: any) {
    const msg = err?.message || String(err);
    console.error(`[WA] Error: ${msg}`);
    return new Response(JSON.stringify({ success: false, error: msg }), {
      headers: { ...corsHeaders, "Content-Type": "application/json" },
      status: 400,
    });
  }
});
