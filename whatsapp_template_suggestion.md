# Guidance: Registering Your Branded Fee Template

To send custom fee reminders while following Meta's rules, you need to register a new template in your **Meta WhatsApp Manager**.

### Step 1: Create New Template
- **Name:** `fee_due_branded`
- **Category:** Utility
- **Language:** English (or your preferred language)

### Step 2: Component Configuration

#### 1. Header (Optional but Recommended)
- **Type:** Text
- **Text:** `{{1}}`
- **Sample Value:** "FEE REMINDER"

#### 2. Body (Required)
- **Text:** `{{1}}` (Wait, if Header is {{1}}, Body will be {{2}})
- **Body Text:** `{{1}}` (Let's use one variable for the entire body so you can change it in the app)
- **Sample Value:** "Dear Parent, your fee is due. Please pay ₹1000."

#### 3. Footer (Recommended)
- **Text:** `{{1}}` (This will be the next variable)
- **Sample Value:** "Shiksha Niketan School"

---

### Meta Configuration Summary (Copy-Paste)

| Component | Text Value | Placeholders |
| :--- | :--- | :--- |
| **Header** | `IMPORTANT: Fee Reminder` | None (or use `{{1}}` for dynamic header) |
| **Body** | `{{1}}` | Used for the entire message from the app |
| **Footer** | `Shiksha Niketan Management` | None |

### Why this works?
By creating a template where the **Body** is just one big placeholder `{{1}}`, we can put your entire custom message (including name, amount, etc.) inside that variable. Meta sees an approved template, and you get to keep your dynamic messages!
