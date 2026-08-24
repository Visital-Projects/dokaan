import { useState, FC } from "react";
import {
  Button,
  Modal,
  ModalBody,
  ModalContent,
  ModalHeader,
  useDisclosure,
} from "@heroui/react";
import {
  LogIn,
  TruckElectric,
  User,
} from "lucide-react";
import { MyButton } from "../custom/MyButton";
import RegisterModal from "./RegisterModal";
import GoogleLoginBtn from "../Functional/GoogleLoginBtn";
import { useTranslation } from "react-i18next";
import { clearRecaptchaVerifier } from "@/lib/firebase";

interface LoginModalProps {
  triggerView?: "btn" | "link" | "icon";
}

export const LoginModal: FC<LoginModalProps> = ({ triggerView = "btn" }) => {
  const { isOpen, onOpen, onOpenChange } = useDisclosure();
  const [isLoading, setIsLoading] = useState(false);
  const { t } = useTranslation();

  const handleModalClose = () => {
    // Cleanup Firebase
    if (window.confirmationResult) {
      window.confirmationResult = undefined;
    }
    if (window.firebaseInstance) {
      clearRecaptchaVerifier(window.firebaseInstance);
    }
  };

  return (
    <>
      {/* Trigger Button */}
      {triggerView === "btn" ? (
        <MyButton
          id="login-btn"
          color="primary"
          onPress={onOpen}
          startContent={<LogIn size={16} />}
          size="responsive"
          variant="flat"
          className="p-0 text-xs"
        >
          {t("login_modal.button")}
        </MyButton>
      ) : triggerView === "icon" ? (
        <Button
          id="login-btn"
          size="sm"
          onPress={onOpen}
          isIconOnly
          className="p-0 rounded-full bg-transparent text-foreground/50 hover:text-foreground/70"
        >
          <User size={20} />
        </Button>
      ) : (
        <div
          className="text-primary-600 text-md underline cursor-pointer"
          onClick={onOpen}
          id="login-btn"
        >
          {t("login_modal.button")}
        </div>
      )}

      {/* Modal */}
      <Modal
        isOpen={isOpen}
        onOpenChange={(open) => {
          if (!open) handleModalClose();
          onOpenChange();
        }}
        placement="center"
        scrollBehavior="inside"
        backdrop="blur"
        size="md"
        classNames={{
          base: "rounded-lg",
          header: "border-b border-divider",
          footer: "border-t border-divider",
        }}
      >
        <ModalContent>
          {() => (
            <>
              <ModalHeader className="flex flex-col gap-1">
                <div className="flex items-center gap-2">
                  <TruckElectric className="text-primary" size={24} />
                  <h2 className="font-semibold">
                    Welcome Back
                  </h2>
                </div>
                <p className="text-sm text-default-500">
                  Continue securely using your Google account.
                </p>
              </ModalHeader>

              <ModalBody className="py-6 flex flex-col items-center justify-center">
                <div className="w-full py-4 flex justify-center">
                  <GoogleLoginBtn
                    isLoading={isLoading}
                    onOpenChange={onOpenChange}
                    setIsLoading={setIsLoading}
                    context="login"
                  />
                </div>
              </ModalBody>
            </>
          )}
        </ModalContent>
      </Modal>

      <RegisterModal />
    </>
  );
};

export default LoginModal;
