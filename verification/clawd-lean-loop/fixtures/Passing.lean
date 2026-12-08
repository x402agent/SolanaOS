theorem cpi_account_order_example :
    (["B","A"].find? (· == "A"), ["B","A"].find? (· == "B")) =
      (some "A", some "B") := rfl
#print axioms cpi_account_order_example
