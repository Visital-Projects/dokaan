import { handleGoogleLogin } from "@/helpers/auth";
import { Button } from "@heroui/react";
import Image from "next/image";
import { FC } from "react";

interface GoogleLoginBtnProps {
  isLoading: boolean;
  setIsLoading: (loading: boolean) => void;
  onOpenChange: () => void;
  context?: "login" | "register";
}

const GoogleLoginBtn: FC<GoogleLoginBtnProps> = ({
  isLoading,
  setIsLoading,
  onOpenChange,
  context = "login",
}) => {

  return (
    <Button
      isDisabled={isLoading}
      variant="bordered"
      className="w-full font-medium mt-4"
      onPress={() => handleGoogleLogin({ setIsLoading, onOpenChange, context })}
      startContent={
        <div className="w-7 h-7 object-cover">
          <Image
            src="/logos/google-logo.png"
            className="w-full h-full"
            alt="Google logo"
            width={50}
            height={50}
          />
        </div>
      }
    >
      Sign up with Google
    </Button>
  );
};

export default GoogleLoginBtn;
