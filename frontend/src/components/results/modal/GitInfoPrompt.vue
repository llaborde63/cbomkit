<template>
  <div ref="modalPrompt">
    <cv-text-input
      class="input"
      label="Link"
      placeholder="Specify the link to the Git repository associated with this CBOM"
      v-model="gitLink"
      @keyup.enter="confirm()"
    />
    <cv-radio-group :vertical="false" style="padding: 18px 0px 8px">
      <cv-radio-button 
        name="group-1" 
        label="Commit ID (recommended)" 
        value="commitID" 
        v-model="selectedOption"
      />
      <cv-radio-button 
        name="group-1" 
        label="Branch" 
        value="branch" 
        v-model="selectedOption"
      />
    </cv-radio-group>
    <cv-text-input
      v-if="selectedOption === 'commitID'"
      class="input"
      label="Commit ID"
      placeholder="Specify the commit ID of the Git repository associated with this CBOM"
      v-model="commitID"
      @keyup.enter="confirm()"
    />
    <cv-text-input
      v-if="selectedOption === 'branch'"
      class="input"
      label="Branch"
      placeholder="Specify the branch of the Git repository associated with this CBOM"
      v-model="gitBranch"
      @keyup.enter="confirm()"
    />
    <div class="bx--label" style="padding-top: 10px">Code hosting service</div>
    <cv-radio-group :vertical="false" style="padding: 4px 0px 8px">
      <cv-radio-button
        name="group-2"
        label="Auto-detect"
        value="auto"
        v-model="provider"
      />
      <cv-radio-button
        name="group-2"
        label="GitHub"
        value="github"
        v-model="provider"
      />
      <cv-radio-button
        name="group-2"
        label="GitLab"
        value="gitlab"
        v-model="provider"
      />
      <cv-radio-button
        name="group-2"
        label="Bitbucket Cloud"
        value="bitbucket"
        v-model="provider"
      />
      <cv-radio-button
        name="group-2"
        label="Bitbucket Server"
        value="bitbucket-server"
        v-model="provider"
      />
    </cv-radio-group>
    <div v-if="provider !== 'auto'" style="font-size: small; padding-bottom: 8px; opacity: 0.75;">
      Use this when the Git URL is a self-hosted/enterprise instance whose domain can't be auto-detected (e.g. github.mycompany.com).
    </div>
    <cv-button
      class="confirm"
      style="margin-top: 24px;"
      :icon="ArrowRight24"
      @click="confirm()"
      :disabled="!gitLink || (selectedOption === 'branch' && !gitBranch) || (selectedOption === 'commitID' && !commitID)"
      >Confirm</cv-button
    >
  </div>
</template>

<script>
import { model } from "@/model.js";
import { ArrowRight24 } from "@carbon/icons-vue";

export default {
  name: "GitInfoPrompt",
  data() {
    return {
      model,
      ArrowRight24,
      gitLink: "",
      gitBranch: "",
      commitID: "",
      selectedOption: "",
      provider: "auto",
    };
  },
  methods: {
    confirm: function () {
      if (this.gitLink && (this.gitBranch || this.commitID)) {
        model.codeOrigin.gitUrl = this.gitLink;
        if (this.selectedOption === "branch") {
          model.codeOrigin.revision = this.gitBranch;
          model.codeOrigin.commitID = null; // remove the commit ID
        }
        if (this.selectedOption === "commitID") {
          model.codeOrigin.commitID = this.commitID;
          model.codeOrigin.revision = null; // remove the branch
        }
        model.codeOrigin.provider = this.provider === "auto" ? null : this.provider;
        this.$emit("confirm-prompt");
      }
    },
    resetModal: function () {
      this.gitLink = model.codeOrigin.gitUrl;
      this.gitBranch = model.codeOrigin.revision;
      this.commitID = model.codeOrigin.commitID;
      this.provider = model.codeOrigin.provider || "auto";

      // If the CBOM contains a branch but not a commit ID, show the branch by default
      if (this.gitBranch && !this.commitID) {
        this.selectedOption = "branch";
      } else {
        this.selectedOption = "commitID";
      }
    }
  },
  beforeMount() {
    this.resetModal();
  },
};
</script>

<style scoped>
.confirm {
  margin-top: 10px;
}
.input {
  padding-bottom: 10px;
}
</style>
