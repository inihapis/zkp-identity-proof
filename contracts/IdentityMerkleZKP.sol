// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "./IdentityMerkleVerifier.sol";

/**
 * @title IdentityMerkleZKP
 * @dev Simplified smart contract for identity verification using ZKP and Merkle Trees
 * @notice This version includes individual identity tracking for direct status checks
 */
contract IdentityMerkleZKP {
    Groth16Verifier private verifier;

    // Essential Merkle tree management
    bytes32 public currentMerkleRoot;

    // Individual identity tracking
    mapping(bytes32 => bool) public approvedIdentities;
    mapping(bytes32 => uint256) public identityApprovalBlock;
    uint256 public totalApprovedIdentities;

    // Administration (Multi-Admin)
    mapping(address => bool) public isAdmin;
    uint256 public adminCount;
    uint256 public requiredApprovals = 2;

    struct RootProposal {
        bytes32 newRoot;
        bytes32[] identityHashes;
        uint256 approvalCount;
        bool executed;
    }

    mapping(uint256 => RootProposal) public proposals;
    mapping(uint256 => mapping(address => bool)) public hasApprovedProposal;
    uint256 public proposalCount;

    // Nullifier tracking to prevent replay attacks
    mapping(bytes32 => bool) public usedNullifiers;

    // Events
    event MerkleRootUpdated(bytes32 indexed oldRoot, bytes32 indexed newRoot);
    event MerkleRootProposed(uint256 indexed proposalId, address indexed proposer, bytes32 indexed newRoot);
    event MerkleRootApproved(uint256 indexed proposalId, address indexed approver);
    event IdentityApproved(bytes32 indexed identityHash);
    event IdentityRevoked(bytes32 indexed identityHash);
    event IdentityVerified(
        address indexed verifier,
        bytes32 indexed leaf,
        bytes32 indexed nullifier
    );
    event AdminAdded(address indexed newAdmin);
    event AdminRemoved(address indexed oldAdmin);

    modifier onlyAdmin() {
        require(isAdmin[msg.sender], "Only admin can perform this action");
        _;
    }

    /**
     * @dev Constructor sets up the verifier and initial admins
     * @param _verifier Address of the Groth16Verifier contract
     * @param _secondAdmin Address of the second admin for multi-admin approval
     */
    constructor(address _verifier, address _secondAdmin) {
        require(_verifier != address(0), "Invalid verifier address");
        require(_secondAdmin != address(0) && _secondAdmin != msg.sender, "Invalid second admin");
        verifier = Groth16Verifier(_verifier);
        isAdmin[msg.sender] = true;
        isAdmin[_secondAdmin] = true;
        adminCount = 2;
        emit AdminAdded(msg.sender);
        emit AdminAdded(_secondAdmin);
    }

    /**
     * @notice Propose a new Merkle root and batch of identities (requires multi-admin approval)
     */
    function proposeMerkleRoot(
        bytes32 newRoot,
        bytes32[] calldata identityHashes
    ) external onlyAdmin returns (uint256 proposalId) {
        require(newRoot != bytes32(0), "Invalid root hash");
        require(identityHashes.length <= 100, "Too many identities");

        proposalId = ++proposalCount;
        proposals[proposalId] = RootProposal({
            newRoot: newRoot,
            identityHashes: identityHashes,
            approvalCount: 1,
            executed: false
        });
        hasApprovedProposal[proposalId][msg.sender] = true;

        emit MerkleRootProposed(proposalId, msg.sender, newRoot);
    }

    /**
     * @notice Approve a proposed Merkle root update; executes when requiredApprovals is reached
     */
    function approveMerkleRoot(uint256 proposalId) external onlyAdmin {
        RootProposal storage p = proposals[proposalId];
        require(p.newRoot != bytes32(0), "Proposal does not exist");
        require(!p.executed, "Proposal already executed");
        require(!hasApprovedProposal[proposalId][msg.sender], "Already approved by this admin");

        hasApprovedProposal[proposalId][msg.sender] = true;
        p.approvalCount++;
        emit MerkleRootApproved(proposalId, msg.sender);

        if (p.approvalCount >= requiredApprovals) {
            p.executed = true;
            bytes32 oldRoot = currentMerkleRoot;
            currentMerkleRoot = p.newRoot;

            for (uint256 i = 0; i < p.identityHashes.length; i++) {
                bytes32 identityHash = p.identityHashes[i];
                if (identityHash != bytes32(0) && !approvedIdentities[identityHash]) {
                    approvedIdentities[identityHash] = true;
                    identityApprovalBlock[identityHash] = block.number;
                    totalApprovedIdentities++;
                    emit IdentityApproved(identityHash);
                }
            }

            emit MerkleRootUpdated(oldRoot, p.newRoot);
        }
    }

    /**
     * @notice Verify identity using ZKP and Merkle inclusion proof
     * @dev Anyone can verify multiple times - no restrictions
     * @param a ZKP proof component a
     * @param b ZKP proof component b
     * @param c ZKP proof component c
     * @param leaf The leaf hash being verified
     * @param nullifier Unique nullifier to prevent replay attacks
     */
    function verifyIdentity(
        uint[2] calldata a,
        uint[2][2] calldata b,
        uint[2] calldata c,
        bytes32 leaf,
        bytes32 nullifier,
        uint256 nonce
    ) external returns (bool) {
        require(currentMerkleRoot != bytes32(0), "No Merkle root set");
        require(!usedNullifiers[nullifier], "Proof already used (nullifier)");

        // Prepare public inputs for verifier: [leaf, nullifier, merkleRoot, nonce]
        uint[4] memory input;
        input[0] = uint256(leaf);
        input[1] = uint256(nullifier);
        input[2] = uint256(currentMerkleRoot);
        input[3] = nonce;

        // Verify the ZKP proof
        bool result = verifier.verifyProof(a, b, c, input);
        require(result, "Invalid ZK proof");

        usedNullifiers[nullifier] = true;

        // Emit event for tracking
        emit IdentityVerified(msg.sender, leaf, nullifier);

        return true;
    }

    /**
     * @notice Approve a single identity without updating Merkle root
     * @dev Use this for individual approvals outside of batch updates
     * @param identityHash Identity hash to approve
     */
    function approveIdentity(bytes32 identityHash) external onlyAdmin {
        require(identityHash != bytes32(0), "Invalid identity hash");
        require(!approvedIdentities[identityHash], "Already approved");

        approvedIdentities[identityHash] = true;
        identityApprovalBlock[identityHash] = block.number;
        totalApprovedIdentities++;

        emit IdentityApproved(identityHash);
    }

    /**
     * @notice Revoke an approved identity
     * @dev This doesn't update the Merkle tree - handle that separately
     * @param identityHash Identity hash to revoke
     */
    function revokeIdentity(bytes32 identityHash) external onlyAdmin {
        require(approvedIdentities[identityHash], "Identity not approved");

        approvedIdentities[identityHash] = false;
        totalApprovedIdentities--;

        emit IdentityRevoked(identityHash);
    }

    /**
     * @notice Transfer admin role to new address
     * @param newAdmin New admin address
     */
    function addAdmin(address newAdmin) external onlyAdmin {
        require(newAdmin != address(0), "Invalid new admin address");
        require(!isAdmin[newAdmin], "Already admin");

        isAdmin[newAdmin] = true;
        adminCount++;
        emit AdminAdded(newAdmin);
    }

    // ==================== VIEW FUNCTIONS ====================

    /**
     * @notice Check if an identity is approved
     * @param identityHash Identity hash to check
     * @return bool True if identity is approved
     */
    function isIdentityApproved(
        bytes32 identityHash
    ) external view returns (bool) {
        return approvedIdentities[identityHash];
    }

    /**
     * @notice Get approval details for an identity
     * @param identityHash Identity hash to query
     * @return approved Whether identity is approved
     * @return approvalBlock Block number when approved (0 if never approved)
     */
    function getIdentityInfo(
        bytes32 identityHash
    ) external view returns (bool approved, uint256 approvalBlock) {
        return (
            approvedIdentities[identityHash],
            identityApprovalBlock[identityHash]
        );
    }

    /**
     * @notice Get contract statistics
     * @return merkleRoot Current Merkle root
     * @return totalIdentities Total number of approved identities
     * @return totalAdmins Total number of admins
     */
    function getContractInfo()
        external
        view
        returns (
            bytes32 merkleRoot,
            uint256 totalIdentities,
            uint256 totalAdmins
        )
    {
        return (currentMerkleRoot, totalApprovedIdentities, adminCount);
    }

    /**
     * @notice Compute identity hash off-chain helper
     * @dev This is a pure function to help compute identity hashes
     * @param nik National Identity Number
     * @param nama Name (as bytes32)
     * @param ttl Date of birth (as number)
     * @param key Secret key (as bytes32)
     * @return The keccak256 hash of the identity data
     */
    function computeIdentityHash(
        uint256 nik,
        bytes32 nama,
        uint256 ttl,
        bytes32 key
    ) external pure returns (bytes32) {
        return keccak256(abi.encodePacked(nik, nama, ttl, key));
    }
}