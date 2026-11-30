# Interface Design for Testability

Good interfaces make testing natural:

1. **Accept dependencies, don't create them**

   ```typescript
   // Testable
   function processOrder(order, paymentGateway) {}

   // Hard to test
   function processOrder(order) {
     const gateway = new StripeGateway();
   }
   ```

2. **Return results, don't produce side effects**

   ```typescript
   // Testable
   function calculateDiscount(cart): Discount {}

   // Hard to test
   function applyDiscount(cart): void {
     cart.total -= discount;
   }
   ```

3. **Small surface area**
   - Fewer methods = fewer tests needed
   - Fewer params = simpler test setup

4. **Check data once, where it enters**

   Parse outside data (a request body, a query result, an env var) into a typed value at the
   boundary. Inside, trust the type: no repeated null checks, no re-validation.

   ```typescript
   // Testable: one place rejects bad input, the logic takes a valid value
   const order = parseOrder(req.body);
   const total = priceOrder(order);

   // Hard to test: every function re-checks, and each check needs its own test
   function priceOrder(body: any) {
     if (!body?.lines) return 0;
   }
   ```

5. **Make the wrong value impossible to write**

   Prefer a type that can't hold an illegal state over a check that catches it: a union of
   states instead of three optional fields, a branded id instead of a bare string. Don't silence
   the compiler (`any`, `as`, `!`, `@ts-ignore`) to get there.
