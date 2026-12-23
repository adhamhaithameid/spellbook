import { useState } from "react";

/** Asks once more in place. Leaving the button cancels. */
export function ConfirmButton(props: {
  label: string;
  confirm: string;
  onConfirm: () => void;
}) {
  const [armed, setArmed] = useState(false);
  return (
    <button
      type="button"
      className={armed ? "danger" : undefined}
      onBlur={() => setArmed(false)}
      onClick={() => {
        if (armed) props.onConfirm();
        setArmed(!armed);
      }}
    >
      {armed ? props.confirm : props.label}
    </button>
  );
}
